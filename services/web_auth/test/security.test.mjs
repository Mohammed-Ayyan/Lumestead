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

async function withBudgetTestServer(options, fn) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'lumestead_budget_'));
  const usagePath = options.usagePath || path.join(tmpDir, 'usage_state.json');
  const secret = '0123456789abcdef0123456789abcdef';
  let fakeNow = options.initialNow ?? Date.UTC(2026, 11, 5, 10, 0, 0);

  const startServer = async () => {
    const srv = createPreviewServer({
      clientId: 'Iv1_test_client',
      clientSecret: 'test_secret',
      sessionSecret: secret,
      allowedOrigin: 'http://localhost:8080',
      demoMonthlyBytes: options.demoMonthlyBytes ?? 1000,
      dailyIpBytes: options.dailyIpBytes ?? 900,
      dailyUserBytes: options.dailyUserBytes ?? 600,
      maxThumbBytes: options.maxThumbBytes ?? 500,
      usageStatePath: usagePath,
      nowFn: () => fakeNow,
      fetchImpl: async (url) => {
        if (String(url).includes('/git/blobs/')) {
          return new Response(Buffer.alloc(options.blobBytes ?? 450), {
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
    await new Promise((r) => srv.listen(0, r));
    return {
      server: srv,
      base: `http://127.0.0.1:${srv.address().port}`,
    };
  };

  const makeCookie = (label) =>
    `lumestead_session=${encodeURIComponent(
      sealSessionCookie({ accessToken: ['ghu', label, '123456'].join('_'), exp: fakeNow + 3600_000 }, secret),
    )}`;

  const activeServers = [];
  const openServer = async () => {
    const inst = await startServer();
    activeServers.push(inst.server);
    return inst;
  };

  try {
    await fn({
      openServer,
      makeCookie,
      setNow: (ts) => {
        fakeNow = ts;
      },
      usagePath,
    });
  } finally {
    for (const srv of activeServers) {
      srv.close();
    }
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

test('Proxy enforces zero media caching via no-store, no-cache, must-revalidate, private headers', async () => {
  await withBudgetTestServer({}, async ({ openServer, makeCookie }) => {
    const { base } = await openServer();
    const sha = 'b'.repeat(40);
    const resp = await fetch(`${base}/api/media/owner/repo/${sha}`, {
      headers: { Cookie: makeCookie('cacheUser') },
    });
    assert.equal(resp.status, 200);
    assert.equal(resp.headers.get('cache-control'), 'no-store, no-cache, must-revalidate, private');
    assert.equal(resp.headers.get('pragma'), 'no-cache');
  });
});

test('Monthly budget emits 80% warning notice header and /auth/session warning status', async () => {
  await withBudgetTestServer({ demoMonthlyBytes: 1000, dailyIpBytes: 2000, dailyUserBytes: 2000 }, async ({ openServer, makeCookie }) => {
    const { base } = await openServer();
    const sha = 'c'.repeat(40);
    const c = makeCookie('warnUser');

    const first = await fetch(`${base}/api/media/owner/repo/${sha}`, { headers: { Cookie: c } });
    assert.equal(first.status, 200);
    assert.equal(first.headers.get('x-lumestead-budget-notice'), null);

    const second = await fetch(`${base}/api/github/user/installations`, { headers: { Cookie: c } });
    assert.equal(second.status, 200);
    assert.equal(second.headers.get('x-lumestead-budget-notice'), 'warning-80pct');

    const sess = await fetch(`${base}/auth/session`, { headers: { Cookie: c } });
    const sessJson = await sess.json();
    assert.equal(sessJson.budget.status, 'warning');
    assert.equal(sessJson.budget.month, '2026-12');
  });
});

test('Monthly budget counter persists atomically across server restarts via USAGE_STATE_PATH', async () => {
  await withBudgetTestServer({ demoMonthlyBytes: 1000, dailyIpBytes: 2000, dailyUserBytes: 2000 }, async ({ openServer, makeCookie }) => {
    const s1 = await openServer();
    const sha = 'd'.repeat(40);
    await fetch(`${s1.base}/api/media/owner/repo/${sha}`, { headers: { Cookie: makeCookie('u1') } });
    await fetch(`${s1.base}/api/github/user`, { headers: { Cookie: makeCookie('u2') } });
    s1.server.close();

    const s2 = await openServer();
    const sess = await fetch(`${s2.base}/auth/session`, { headers: { Cookie: makeCookie('u2') } });
    const sessJson = await sess.json();
    assert.equal(sessJson.budget.status, 'warning');
    assert.ok(sessJson.budget.usedBytes >= 800);
  });
});

test('Monthly budget at 100% disables proxy and media endpoints and serves download page', async () => {
  await withBudgetTestServer({ demoMonthlyBytes: 800, dailyIpBytes: 2000, dailyUserBytes: 2000 }, async ({ openServer, makeCookie }) => {
    const { base } = await openServer();
    const sha = 'e'.repeat(40);
    const c = makeCookie('limitUser');

    await fetch(`${base}/api/media/owner/repo/${sha}`, { headers: { Cookie: c } });
    const over = await fetch(`${base}/api/media/owner/repo/${sha}`, { headers: { Cookie: c } });
    assert.equal(over.status, 200);
    assert.equal(over.headers.get('x-lumestead-budget-notice'), 'exceeded-100pct');

    const blockedGh = await fetch(`${base}/api/github/user/installations`, { headers: { Cookie: c } });
    assert.equal(blockedGh.status, 503);
    const blockedGhJson = await blockedGh.json();
    assert.equal(blockedGhJson.error, 'monthly_budget_exceeded');
    assert.equal(blockedGhJson.message, 'Demo limit reached this month. Download the app');

    const blockedMedia = await fetch(`${base}/api/media/owner/repo/${sha}`, { headers: { Cookie: c } });
    assert.equal(blockedMedia.status, 503);

    const limitPage = await fetch(`${base}/limit`);
    assert.equal(limitPage.status, 503);
    const html = await limitPage.text();
    assert.equal(html.includes('Demo limit reached this month. Download the app'), true);
    assert.equal(html.includes('Download Windows Installer'), true);
    assert.equal(html.includes('Download Android APK'), true);
  });
});

test('Monthly budget resets counter cleanly on UTC calendar month rollover', async () => {
  await withBudgetTestServer({ demoMonthlyBytes: 800, dailyIpBytes: 2000, dailyUserBytes: 2000 }, async ({ openServer, makeCookie, setNow }) => {
    const { base } = await openServer();
    const sha = 'f'.repeat(40);
    await fetch(`${base}/api/media/owner/repo/${sha}`, { headers: { Cookie: makeCookie('r1') } });
    await fetch(`${base}/api/media/owner/repo/${sha}`, { headers: { Cookie: makeCookie('r1') } });

    const preRoll = await (await fetch(`${base}/auth/session`, { headers: { Cookie: makeCookie('r1') } })).json();
    assert.equal(preRoll.budget.status, 'exceeded');

    setNow(Date.UTC(2027, 0, 1, 0, 5, 0));
    const postRoll = await (await fetch(`${base}/auth/session`, { headers: { Cookie: makeCookie('r1') } })).json();
    assert.equal(postRoll.budget.month, '2027-01');
    assert.equal(postRoll.budget.usedBytes, 0);
    assert.equal(postRoll.budget.status, 'ok');
  });
});

test('Per-user daily quota enforces 429 scope user independently of monthly cap', async () => {
  await withBudgetTestServer({ demoMonthlyBytes: 5000, dailyIpBytes: 2000, dailyUserBytes: 600 }, async ({ openServer, makeCookie }) => {
    const { base } = await openServer();
    const c = makeCookie('dailyUser');
    await fetch(`${base}/api/github/user/installations`, { headers: { Cookie: c } });
    await fetch(`${base}/api/github/user/installations`, { headers: { Cookie: c } });

    const blocked = await fetch(`${base}/api/github/user`, { headers: { Cookie: c } });
    assert.equal(blocked.status, 429);
    const body = await blocked.json();
    assert.equal(body.error, 'daily_quota_exceeded');
    assert.equal(body.scope, 'user');
  });
});

test('Per-IP daily quota enforces 429 scope ip across multiple signed-in users', async () => {
  await withBudgetTestServer({ demoMonthlyBytes: 5000, dailyIpBytes: 850, dailyUserBytes: 600 }, async ({ openServer, makeCookie }) => {
    const { base } = await openServer();
    const sha = '1'.repeat(40);
    await fetch(`${base}/api/media/owner/repo/${sha}`, { headers: { Cookie: makeCookie('ipUserA') } });
    await fetch(`${base}/api/media/owner/repo/${sha}`, { headers: { Cookie: makeCookie('ipUserB') } });

    const blocked = await fetch(`${base}/api/github/user`, { headers: { Cookie: makeCookie('ipUserB') } });
    assert.equal(blocked.status, 429);
    const body = await blocked.json();
    assert.equal(body.error, 'daily_quota_exceeded');
    assert.equal(body.scope, 'ip');
  });
});

test('Oversized media blob exceeds PREVIEW_MAX_THUMB_BYTES and returns 413', async () => {
  await withBudgetTestServer({ maxThumbBytes: 500, blobBytes: 650, demoMonthlyBytes: 5000, dailyIpBytes: 2000, dailyUserBytes: 2000 }, async ({ openServer, makeCookie }) => {
    const { base } = await openServer();
    const sha = '2'.repeat(40);
    const resp = await fetch(`${base}/api/media/owner/repo/${sha}`, {
      headers: { Cookie: makeCookie('bigBlobUser') },
    });
    assert.equal(resp.status, 413);
  });
});
