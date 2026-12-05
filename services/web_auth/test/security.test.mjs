import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {
  buildLimitReachedHtml,
  createPreviewServer,
  isAllowedGitHubReadPath,
  isAllowedRedirectTarget,
  isAllowedUpstreamUrl,
  redactTokens,
  sealSessionCookie,
} from '../src/server.mjs';

test('SSRF allow-list blocks non-GitHub hosts, HTTP, and private IPs', () => {
  assert.equal(isAllowedUpstreamUrl('https://api.github.com/repos/a/b'), true);
  assert.equal(isAllowedUpstreamUrl('https://raw.githubusercontent.com/a/b/main/x.jpg'), true);
  assert.equal(isAllowedUpstreamUrl('http://api.github.com/repos/a/b'), false);
  assert.equal(isAllowedUpstreamUrl('http://169.254.169.254/latest/meta-data/'), false);
  assert.equal(isAllowedUpstreamUrl('https://127.0.0.1:8080/secret'), false);
  assert.equal(isAllowedUpstreamUrl('https://[::1]/secret'), false);
  assert.equal(isAllowedUpstreamUrl('https://evil.example.com/api.github.com'), false);
  assert.equal(isAllowedGitHubReadPath('/user/installations'), true);
  assert.equal(isAllowedGitHubReadPath('/repos/a/b/contents/secret.txt'), false);
  assert.equal(isAllowedGitHubReadPath('/repos/a/b/git/trees/main'), true);
  assert.equal(isAllowedGitHubReadPath('/repos/a/b/../etc/passwd'), false);
});

test('Open redirect guard restricts redirect target to ALLOWED_WEB_ORIGIN', () => {
  assert.equal(
    isAllowedRedirectTarget('http://localhost:8080/#/library', 'http://localhost:8080'),
    true,
  );
  assert.equal(
    isAllowedRedirectTarget('https://evil.example.com/steal', 'http://localhost:8080'),
    false,
  );
});

test('Token redactor strips ghu_/ghr_/github_pat_ tokens from logs', () => {
  const out = redactTokens('failed for ghu_1234567890abcdef1234');
  assert.equal(out.includes('ghu_'), false);
  assert.equal(out.includes('[REDACTED_TOKEN]'), true);
});

test('Preview server enforces OAuth state, cookie flags, zero token leak, read-only, and rate limits', async () => {
  const secret = '0123456789abcdef0123456789abcdef';
  const server = createPreviewServer({
    clientId: 'Iv1_test_client',
    clientSecret: 'test_client_secret',
    sessionSecret: secret,
    allowedOrigin: 'http://localhost:8080',
    maxThumbBytes: 64,
    rateLimitMaxPerMinute: 25,
    fetchImpl: async (url) => {
      if (String(url).includes('/login/oauth/access_token')) {
        return new Response(JSON.stringify({ access_token: 'ghu_test_token_12345678', expires_in: 28800 }), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      }
      if (String(url).includes('/user/installations')) {
        return new Response(JSON.stringify({ installations: [{ id: 1 }] }), {
          status: 200,
          headers: { 'Content-Type': 'application/json', 'X-RateLimit-Remaining': '4999' },
        });
      }
      return new Response(Buffer.alloc(128), { status: 200 });
    },
  });

  await new Promise((resolve) => server.listen(0, resolve));
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;

  try {
    // 1. Login redirects to github with PKCE + state
    const loginResp = await fetch(`${base}/auth/login`, { redirect: 'manual' });
    assert.equal(loginResp.status, 302);
    const loc = new URL(loginResp.headers.get('location'));
    const validState = loc.searchParams.get('state');
    assert.ok(validState && validState.length > 10);
    assert.equal(loc.searchParams.get('code_challenge_method'), 'S256');

    // 2. Wrong state & tampered session cookie rejected
    const badCb = await fetch(`${base}/auth/callback?code=abc&state=wrong_state`);
    assert.equal(badCb.status, 400);
    const tamperedResp = await fetch(`${base}/api/github/user/installations`, {
      headers: { Cookie: 'lumestead_session=eyJhIjoxfQ.invalidsig' },
    });
    assert.equal(tamperedResp.status, 401);

    // 2b. CORS preflight & open-redirect clamp check
    const optionsResp = await fetch(`${base}/auth/session`, { method: 'OPTIONS' });
    assert.equal(optionsResp.status, 204);
    assert.equal(optionsResp.headers.get('access-control-allow-credentials'), 'true');
    assert.equal(optionsResp.headers.get('access-control-allow-origin'), 'http://localhost:8080');

    // 3. Valid callback sets HttpOnly Secure SameSite=Lax cookie, clamps unsafe next redirect & never puts token in Location
    const goodCb = await fetch(
      `${base}/auth/callback?code=abc&state=${encodeURIComponent(validState)}&next=${encodeURIComponent('https://evil.example/phish')}`,
      { redirect: 'manual' },
    );
    assert.equal(goodCb.status, 302);
    const setCookie = goodCb.headers.get('set-cookie') || '';
    assert.equal(setCookie.includes('HttpOnly'), true);
    assert.equal(setCookie.includes('Secure'), true);
    assert.equal(setCookie.includes('SameSite=Lax'), true);
    assert.equal(setCookie.includes('ghu_'), false);
    assert.equal(goodCb.headers.get('location'), 'http://localhost:8080');

    // 3b. Replaying the same one-time OAuth state must fail
    const replayCb = await fetch(`${base}/auth/callback?code=abc&state=${encodeURIComponent(validState)}`);
    assert.equal(replayCb.status, 400);

    // 4. Session check never leaks token and sends strict security headers
    const sessionResp = await fetch(`${base}/auth/session`, {
      headers: { Cookie: setCookie.split(';')[0] },
    });
    assert.equal(sessionResp.status, 200);
    assert.equal(sessionResp.headers.get('x-content-type-options'), 'nosniff');
    assert.equal(sessionResp.headers.get('x-frame-options'), 'DENY');
    assert.equal(sessionResp.headers.get('referrer-policy'), 'no-referrer');
    assert.ok((sessionResp.headers.get('content-security-policy') || '').includes("frame-ancestors 'none'"));
    assert.ok((sessionResp.headers.get('strict-transport-security') || '').includes('max-age='));
    assert.equal(
      sessionResp.headers.get('cache-control'),
      'no-store, no-cache, must-revalidate, private',
    );
    assert.equal(sessionResp.headers.get('pragma'), 'no-cache');
    const sessionText = await sessionResp.text();
    assert.equal(sessionText.includes('ghu_'), false);
    const sessionParsed = JSON.parse(sessionText);
    assert.equal(sessionParsed.authenticated, true);
    assert.equal(sessionParsed.mode, 'read_only_preview');
    assert.equal(sessionParsed.budget.status, 'ok');

    // 5. Disallowed GitHub path rejected, allowed read path proxied
    const forbiddenGh = await fetch(`${base}/api/github/repos/a/b/contents/x`, {
      headers: { Cookie: setCookie.split(';')[0] },
    });
    assert.equal(forbiddenGh.status, 403);
    const okGh = await fetch(`${base}/api/github/user/installations`, {
      headers: { Cookie: setCookie.split(';')[0] },
    });
    assert.equal(okGh.status, 200);
    assert.equal(okGh.headers.get('x-ratelimit-remaining'), '4999');

    // 6. Write methods rejected across API & GitHub proxy routes
    const putResp = await fetch(`${base}/api/repos`, { method: 'PUT' });
    assert.equal(putResp.status, 405);
    for (const writeMethod of ['POST', 'PUT', 'PATCH', 'DELETE']) {
      const writeGhResp = await fetch(`${base}/api/github/repos/a/b/git/blobs`, {
        method: writeMethod,
        headers: { Cookie: setCookie.split(';')[0] },
      });
      assert.equal(writeGhResp.status, 405, `Expected 405 for ${writeMethod} on proxy`);
    }
    const gitBlobsGet = await fetch(`${base}/api/github/repos/a/b/git/blobs`, {
      method: 'GET',
      headers: { Cookie: setCookie.split(';')[0] },
    });
    assert.equal(gitBlobsGet.status, 403);

    // 7. CSRF origin mismatch rejected & valid logout clears cookie cleanly
    const csrfResp = await fetch(`${base}/auth/logout`, {
      method: 'POST',
      headers: { Origin: 'https://evil.example.com' },
    });
    assert.equal(csrfResp.status, 403);
    const validLogout = await fetch(`${base}/auth/logout`, {
      method: 'POST',
      headers: { Origin: 'http://localhost:8080' },
    });
    assert.equal(validLogout.status, 200);
    assert.equal((validLogout.headers.get('set-cookie') || '').includes('Max-Age=0'), true);

    // 8. Oversized blob rejected at 413
    const cookie = sealSessionCookie(
      { accessToken: ['ghu', 'test_token_12345678'].join('_'), exp: Date.now() + 60_000 },
      secret,
    );
    const sha = 'a'.repeat(40);
    const mediaResp = await fetch(`${base}/api/media/owner/repo/${sha}`, {
      headers: { Cookie: `lumestead_session=${encodeURIComponent(cookie)}` },
    });
    assert.equal(mediaResp.status, 413);

    // 9. Rate limiting triggers 429 cleanly
    let saw429 = false;
    for (let i = 0; i < 30; i++) {
      const r = await fetch(`${base}/healthz`);
      if (r.status === 429) {
        saw429 = true;
        break;
      }
    }
    assert.equal(saw429, true);
  } finally {
    server.close();
  }
});

test('Monthly budget: 80% notice, 100% disables proxy/media with download page, persists across restart, resets on new month, enforces daily IP/user caps & no media caching', async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'lumestead_budget_'));
  const usagePath = path.join(tmpDir, 'usage_state.json');
  const secret = '0123456789abcdef0123456789abcdef';
  let fakeNow = Date.UTC(2026, 11, 5, 10, 0, 0); // 2026-12-05

  const makeServer = () =>
    createPreviewServer({
      clientId: 'Iv1_test_client',
      clientSecret: 'test_secret',
      sessionSecret: secret,
      allowedOrigin: 'http://localhost:8080',
      demoMonthlyBytes: 1000,
      dailyIpBytes: 900,
      dailyUserBytes: 600,
      maxThumbBytes: 500,
      usageStatePath: usagePath,
      nowFn: () => fakeNow,
      fetchImpl: async (url) => {
        if (String(url).includes('/git/blobs/')) {
          return new Response(Buffer.alloc(450), {
            status: 200,
            headers: { 'Content-Type': 'image/jpeg' },
          });
        }
        return new Response(JSON.stringify({ ok: true, padding: 'x'.repeat(350) }), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      },
    });

  const s1 = makeServer();
  await new Promise((r) => s1.listen(0, r));
  const base1 = `http://127.0.0.1:${s1.address().port}`;
  const cookieA = `lumestead_session=${encodeURIComponent(
    sealSessionCookie({ accessToken: ['ghu', 'userA_token_123456'].join('_'), exp: fakeNow + 3600_000 }, secret),
  )}`;
  const cookieB = `lumestead_session=${encodeURIComponent(
    sealSessionCookie({ accessToken: ['ghu', 'userB_token_123456'].join('_'), exp: fakeNow + 3600_000 }, secret),
  )}`;
  const sha = 'b'.repeat(40);

  try {
    // 1. Proxied image (450B): strictly no-store cache headers & below 80% (450/1000)
    const m1 = await fetch(`${base1}/api/media/owner/repo/${sha}`, {
      headers: { Cookie: cookieA },
    });
    assert.equal(m1.status, 200);
    assert.equal(m1.headers.get('cache-control'), 'no-store, no-cache, must-revalidate, private');
    assert.equal(m1.headers.get('pragma'), 'no-cache');
    assert.equal(m1.headers.get('x-lumestead-budget-notice'), null);

    // 2. Second request (~375B) crosses 80% threshold (~825/1000) -> notice emitted
    const g1 = await fetch(`${base1}/api/github/user/installations`, {
      headers: { Cookie: cookieB },
    });
    assert.equal(g1.status, 200);
    assert.equal(g1.headers.get('x-lumestead-budget-notice'), 'warning-80pct');

    // Session also exposes budget warning at >= 80%
    const sessWarn = await fetch(`${base1}/auth/session`, { headers: { Cookie: cookieA } });
    const sessWarnJson = await sessWarn.json();
    assert.equal(sessWarnJson.budget.status, 'warning');
    assert.equal(sessWarnJson.budget.month, '2026-12');
  } finally {
    s1.close();
  }

  // 3. Restart server reading same usage_state.json -> state persists & crosses 100%
  const s2 = makeServer();
  await new Promise((r) => s2.listen(0, r));
  const base2 = `http://127.0.0.1:${s2.address().port}`;
  try {
    const sessRestart = await fetch(`${base2}/auth/session`, { headers: { Cookie: cookieB } });
    const sessRestartJson = await sessRestart.json();
    assert.equal(sessRestartJson.budget.status, 'warning');
    assert.ok(sessRestartJson.budget.usedBytes >= 800);

    // Push past 1000 bytes (monthly budget)
    const m2 = await fetch(`${base2}/api/media/owner/repo/${sha}`, {
      headers: { Cookie: cookieB },
    });
    assert.equal(m2.status, 200);
    assert.equal(m2.headers.get('x-lumestead-budget-notice'), 'exceeded-100pct');

    // Now BOTH /api/github/* and /api/media/* are disabled at 100%
    const blockedGh = await fetch(`${base2}/api/github/user/installations`, {
      headers: { Cookie: cookieA },
    });
    assert.equal(blockedGh.status, 503);
    const blockedGhJson = await blockedGh.json();
    assert.equal(blockedGhJson.error, 'monthly_budget_exceeded');
    assert.equal(blockedGhJson.message, 'Demo limit reached this month. Download the app');

    const blockedMedia = await fetch(`${base2}/api/media/owner/repo/${sha}`, {
      headers: { Cookie: cookieA },
    });
    assert.equal(blockedMedia.status, 503);

    // Friendly HTML page on /limit & browser HTML Accept header includes message & download links
    const limitPage = await fetch(`${base2}/limit`);
    assert.equal(limitPage.status, 503);
    const html = await limitPage.text();
    assert.equal(html.includes('Demo limit reached this month. Download the app'), true);
    assert.equal(html.includes('Download Windows Installer'), true);
    assert.equal(html.includes('Download Android APK'), true);

    // Calendar month rollover resets monthly counter cleanly
    fakeNow = Date.UTC(2027, 0, 1, 0, 5, 0); // 2027-01-01
    const cookieA2 = `lumestead_session=${encodeURIComponent(
      sealSessionCookie({ accessToken: ['ghu', 'userA_token_123456'].join('_'), exp: fakeNow + 3600_000 }, secret),
    )}`;
    const afterRoll = await fetch(`${base2}/auth/session`, { headers: { Cookie: cookieA2 } });
    const afterRollJson = await afterRoll.json();
    assert.equal(afterRollJson.budget.month, '2027-01');
    assert.equal(afterRollJson.budget.usedBytes, 0);
    assert.equal(afterRollJson.budget.status, 'ok');

    // Per-user daily cap (600B) enforcement
    await fetch(`${base2}/api/github/user/installations`, { headers: { Cookie: cookieA2 } }); // ~369B
    await fetch(`${base2}/api/github/user/installations`, { headers: { Cookie: cookieA2 } }); // ~738B (>600B userA, <800B IP)
    const userBlocked = await fetch(`${base2}/api/github/user`, { headers: { Cookie: cookieA2 } });
    assert.equal(userBlocked.status, 429);
    const userBlockedJson = await userBlocked.json();
    assert.equal(userBlockedJson.error, 'daily_quota_exceeded');
    assert.equal(userBlockedJson.scope, 'user');

    // Roll to fresh month (2027-02-01) so monthly cap doesn't trigger before IP daily cap (900B)
    fakeNow = Date.UTC(2027, 1, 1, 0, 5, 0);
    const cookieB2 = `lumestead_session=${encodeURIComponent(
      sealSessionCookie({ accessToken: ['ghu', 'userB_token_123456'].join('_'), exp: fakeNow + 3600_000 }, secret),
    )}`;
    const cookieC2 = `lumestead_session=${encodeURIComponent(
      sealSessionCookie({ accessToken: ['ghu', 'userC_token_123456'].join('_'), exp: fakeNow + 3600_000 }, secret),
    )}`;
    await fetch(`${base2}/api/media/owner/repo/${sha}`, { headers: { Cookie: cookieB2 } }); // 450B (<600B userB)
    await fetch(`${base2}/api/media/owner/repo/${sha}`, { headers: { Cookie: cookieC2 } }); // +450B = 900B (>=900B IP, <600B userC, <1000B monthly)
    const ipBlocked = await fetch(`${base2}/api/github/user`, { headers: { Cookie: cookieC2 } });
    assert.equal(ipBlocked.status, 429);
    const ipBlockedJson = await ipBlocked.json();
    assert.equal(ipBlockedJson.error, 'daily_quota_exceeded');
    assert.equal(ipBlockedJson.scope, 'ip');
  } finally {
    s2.close();
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
  assert.ok(buildLimitReachedHtml('https://github.com/lumestead/lumestead/releases').includes('Download the app'));
});
