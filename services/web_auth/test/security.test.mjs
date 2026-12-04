import test from 'node:test';
import assert from 'node:assert/strict';
import {
  createPreviewServer,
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
  assert.equal(isAllowedUpstreamUrl('https://evil.example.com/api.github.com'), false);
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

test('Preview server is strictly read-only and enforces CSRF + byte caps', async () => {
  const secret = '0123456789abcdef0123456789abcdef';
  const server = createPreviewServer({
    sessionSecret: secret,
    allowedOrigin: 'http://localhost:8080',
    maxThumbBytes: 64,
    fetchImpl: async () => new Response(Buffer.alloc(128), { status: 200 }),
  });

  await new Promise((resolve) => server.listen(0, resolve));
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;

  try {
    // Write methods rejected
    const putResp = await fetch(`${base}/api/repos`, { method: 'PUT' });
    assert.equal(putResp.status, 405);

    // CSRF origin mismatch on logout rejected
    const csrfResp = await fetch(`${base}/auth/logout`, {
      method: 'POST',
      headers: { Origin: 'https://evil.example.com' },
    });
    assert.equal(csrfResp.status, 403);

    // Oversized blob rejected at 413
    const cookie = sealSessionCookie(
      { accessToken: 'ghu_test_token_12345678', exp: Date.now() + 60_000 },
      secret,
    );
    const sha = 'a'.repeat(40);
    const mediaResp = await fetch(`${base}/api/media/owner/repo/${sha}`, {
      headers: { Cookie: `lumestead_session=${encodeURIComponent(cookie)}` },
    });
    assert.equal(mediaResp.status, 413);
  } finally {
    server.close();
  }
});
