import test from 'node:test';
import assert from 'node:assert/strict';
import {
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
    assert.equal(sessionResp.headers.get('cache-control'), 'no-store');
    const sessionText = await sessionResp.text();
    assert.equal(sessionText.includes('ghu_'), false);
    assert.deepEqual(JSON.parse(sessionText), { authenticated: true, mode: 'read_only_preview' });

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
      { accessToken: 'ghu_test_token_12345678', exp: Date.now() + 60_000 },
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
