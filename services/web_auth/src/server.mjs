import crypto from 'node:crypto';
import http from 'node:http';
import { pathToFileURL } from 'node:url';

const ALLOWED_UPSTREAM_HOSTS = new Set([
  'api.github.com',
  'raw.githubusercontent.com',
  'objects.githubusercontent.com',
]);

const ALLOWED_GITHUB_READ_PATHS = [
  /^\/user$/,
  /^\/user\/installations$/,
  /^\/user\/installations\/\d+\/repositories$/,
  /^\/repos\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/branches$/,
  /^\/repos\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/git\/trees\/[A-Za-z0-9_.-]+$/,
  /^\/repos\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/git\/blobs\/[a-fA-F0-9]{40}$/,
];

const TOKEN_REDACT_RE = /\b(gh[pousr]_[A-Za-z0-9_]{12,}|github_pat_[A-Za-z0-9_]{16,})\b/g;

export function redactTokens(text) {
  return String(text).replace(TOKEN_REDACT_RE, '[REDACTED_TOKEN]');
}

export function isAllowedUpstreamUrl(rawUrl) {
  let parsed;
  try {
    parsed = new URL(rawUrl);
  } catch {
    return false;
  }
  if (parsed.protocol !== 'https:') return false;
  if (!ALLOWED_UPSTREAM_HOSTS.has(parsed.hostname.toLowerCase())) return false;
  return true;
}

export function isAllowedGitHubReadPath(apiPath) {
  return ALLOWED_GITHUB_READ_PATHS.some((re) => re.test(apiPath));
}

export function isAllowedRedirectTarget(targetUrl, allowedOrigin) {
  try {
    const parsed = new URL(targetUrl);
    const allowed = new URL(allowedOrigin);
    return parsed.origin === allowed.origin;
  } catch {
    return false;
  }
}

export function buildSecurityHeaders(allowedOrigin) {
  return {
    'Vary': 'Origin',
    'Content-Security-Policy':
      "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; media-src 'self' blob:; connect-src 'self'; frame-ancestors 'none'; object-src 'none'; base-uri 'self'",
    'Strict-Transport-Security': 'max-age=31536000; includeSubDomains',
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer',
    'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',
    'Access-Control-Allow-Origin': allowedOrigin,
    'Access-Control-Allow-Credentials': 'true',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers':
      'Content-Type, If-None-Match, X-GitHub-Api-Version, Authorization',
    'Access-Control-Expose-Headers':
      'ETag, X-RateLimit-Remaining, X-RateLimit-Limit, X-RateLimit-Reset, Retry-After',
  };
}

function signPayload(payloadB64, secret) {
  return crypto
    .createHmac('sha256', secret)
    .update(payloadB64)
    .digest('base64url');
}

export function sealSessionCookie(data, secret) {
  const payload = Buffer.from(JSON.stringify(data), 'utf8').toString('base64url');
  const sig = signPayload(payload, secret);
  return `${payload}.${sig}`;
}

export function openSessionCookie(cookieVal, secret) {
  if (!cookieVal || !cookieVal.includes('.')) return null;
  const [payload, sig] = cookieVal.split('.');
  const expected = signPayload(payload, secret);
  const a = Buffer.from(sig, 'utf8');
  const b = Buffer.from(expected, 'utf8');
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;
  try {
    return JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'));
  } catch {
    return null;
  }
}

function parseCookies(req) {
  const header = req.headers.cookie || '';
  const map = {};
  for (const part of header.split(';')) {
    const idx = part.indexOf('=');
    if (idx === -1) continue;
    const k = part.slice(0, idx).trim();
    const v = part.slice(idx + 1).trim();
    map[k] = decodeURIComponent(v);
  }
  return map;
}

/**
 * Creates the Lumestead read-only auth + stateless proxy server.
 * By design (Rule B1), NO write endpoints (POST/PUT/PATCH/DELETE to GitHub) exist,
 * and tokens stay strictly server-side inside HTTP-only signed cookies.
 */
export function createPreviewServer({
  clientId = process.env.GITHUB_CLIENT_ID || '',
  clientSecret = process.env.GITHUB_CLIENT_SECRET || '',
  sessionSecret = process.env.SESSION_COOKIE_SECRET || crypto.randomBytes(32).toString('hex'),
  allowedOrigin = process.env.ALLOWED_WEB_ORIGIN || 'http://localhost:8080',
  maxItems = Number(process.env.PREVIEW_MAX_ITEMS || 250),
  maxThumbBytes = Number(process.env.PREVIEW_MAX_THUMB_BYTES || 5 * 1024 * 1024),
  rateLimitMaxPerMinute = Number(process.env.PREVIEW_RATE_LIMIT_PER_MIN || 120),
  fetchImpl = globalThis.fetch,
} = {}) {
  const pendingStates = new Map();
  const ipBuckets = new Map();

  function checkRateLimit(ip) {
    const now = Date.now();
    const entry = ipBuckets.get(ip) || { count: 0, resetAt: now + 60_000 };
    if (now > entry.resetAt) {
      entry.count = 0;
      entry.resetAt = now + 60_000;
    }
    entry.count += 1;
    ipBuckets.set(ip, entry);
    return entry.count <= rateLimitMaxPerMinute;
  }

  return http.createServer(async (req, res) => {
    const secHeaders = buildSecurityHeaders(allowedOrigin);
    for (const [k, v] of Object.entries(secHeaders)) {
      res.setHeader(k, v);
    }

    const method = (req.method || 'GET').toUpperCase();
    if (method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }

    const ip = req.socket.remoteAddress || 'unknown';
    if (!checkRateLimit(ip)) {
      res.writeHead(429, { 'Content-Type': 'application/json', 'Retry-After': '60' });
      res.end(JSON.stringify({ error: 'rate_limit_exceeded' }));
      return;
    }

    const url = new URL(req.url || '/', 'http://localhost');

    if (method === 'GET' && url.pathname === '/healthz') {
      res.writeHead(200, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      res.end(JSON.stringify({ ok: true, mode: 'read_only_preview', maxItems }));
      return;
    }

    if (method === 'GET' && url.pathname === '/auth/session') {
      const cookies = parseCookies(req);
      const session = openSessionCookie(cookies.lumestead_session, sessionSecret);
      const authenticated = Boolean(session && session.exp > Date.now() && session.accessToken);
      res.writeHead(200, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      res.end(JSON.stringify({ authenticated, mode: 'read_only_preview' }));
      return;
    }

    if (method === 'GET' && url.pathname === '/auth/login') {
      if (!clientId) {
        res.writeHead(503, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'github_app_not_configured' }));
        return;
      }
      const state = crypto.randomBytes(24).toString('base64url');
      const verifier = crypto.randomBytes(32).toString('base64url');
      const challenge = crypto
        .createHash('sha256')
        .update(verifier)
        .digest('base64url');
      const nextUrl = url.searchParams.get('next') || allowedOrigin;
      pendingStates.set(state, { verifier, nextUrl, expiresAt: Date.now() + 600_000 });
      const authUrl = new URL('https://github.com/login/oauth/authorize');
      authUrl.searchParams.set('client_id', clientId);
      authUrl.searchParams.set('state', state);
      authUrl.searchParams.set('code_challenge', challenge);
      authUrl.searchParams.set('code_challenge_method', 'S256');
      res.writeHead(302, { Location: authUrl.toString() });
      res.end();
      return;
    }

    if (method === 'GET' && url.pathname === '/auth/callback') {
      const code = url.searchParams.get('code') || '';
      const state = url.searchParams.get('state') || '';
      const pending = pendingStates.get(state);
      pendingStates.delete(state);
      if (!pending || pending.expiresAt < Date.now() || !code) {
        res.writeHead(400, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
        res.end(JSON.stringify({ error: 'invalid_oauth_state' }));
        return;
      }

      const tokenResp = await fetchImpl('https://github.com/login/oauth/access_token', {
        method: 'POST',
        headers: {
          Accept: 'application/json',
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          client_id: clientId,
          client_secret: clientSecret,
          code,
          code_verifier: pending.verifier,
        }),
      });
      const tokenJson = await tokenResp.json();
      if (!tokenJson.access_token) {
        res.writeHead(401, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
        res.end(JSON.stringify({ error: 'token_exchange_failed' }));
        return;
      }

      const sealed = sealSessionCookie(
        {
          accessToken: tokenJson.access_token,
          exp: Date.now() + Number(tokenJson.expires_in || 28800) * 1000,
        },
        sessionSecret,
      );
      const returnTo = url.searchParams.get('next') || pending.nextUrl || allowedOrigin;
      const safeRedirect = isAllowedRedirectTarget(returnTo, allowedOrigin)
        ? returnTo
        : allowedOrigin;

      res.writeHead(302, {
        Location: safeRedirect,
        'Set-Cookie': `lumestead_session=${encodeURIComponent(sealed)}; HttpOnly; Secure; SameSite=Lax; Path=/; Max-Age=28800`,
      });
      res.end();
      return;
    }

    if (method === 'POST' && url.pathname === '/auth/logout') {
      const origin = req.headers.origin;
      if (origin && origin !== allowedOrigin) {
        res.writeHead(403, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'csrf_origin_mismatch' }));
        return;
      }
      res.writeHead(200, {
        'Content-Type': 'application/json',
        'Cache-Control': 'no-store',
        'Set-Cookie': 'lumestead_session=; HttpOnly; Secure; SameSite=Lax; Path=/; Max-Age=0',
      });
      res.end(JSON.stringify({ disconnected: true }));
      return;
    }

    // Strict allow-listed read-only GitHub REST proxy: /api/github/*
    if (method === 'GET' && url.pathname.startsWith('/api/github/')) {
      const cookies = parseCookies(req);
      const session = openSessionCookie(cookies.lumestead_session, sessionSecret);
      if (!session || session.exp < Date.now() || !session.accessToken) {
        res.writeHead(401, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
        res.end(JSON.stringify({ error: 'unauthorized' }));
        return;
      }
      const apiPath = url.pathname.slice('/api/github'.length);
      if (!isAllowedGitHubReadPath(apiPath)) {
        res.writeHead(403, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'forbidden_github_endpoint' }));
        return;
      }
      const targetUrl = `https://api.github.com${apiPath}${url.search}`;
      if (!isAllowedUpstreamUrl(targetUrl)) {
        res.writeHead(400, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'blocked_upstream' }));
        return;
      }

      const upstream = await fetchImpl(targetUrl, {
        headers: {
          Authorization: `Bearer ${session.accessToken}`,
          Accept: 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          'User-Agent': 'Lumestead-ReadOnly-Preview/1.0',
          ...(req.headers['if-none-match'] ? { 'If-None-Match': String(req.headers['if-none-match']) } : {}),
        },
      });
      const outHeaders = {
        'Content-Type': upstream.headers.get('content-type') || 'application/json',
        'Cache-Control': 'no-store',
      };
      for (const h of ['etag', 'x-ratelimit-remaining', 'x-ratelimit-limit', 'x-ratelimit-reset', 'retry-after']) {
        const val = upstream.headers.get(h);
        if (val) outHeaders[h] = val;
      }
      const rawBuf = Buffer.from(await upstream.arrayBuffer());
      res.writeHead(upstream.status, outHeaders);
      res.end(rawBuf);
      return;
    }

    // Strict allow-listed stateless read-only media proxy: /api/media/:owner/:repo/:sha
    const mediaMatch = url.pathname.match(
      /^\/api\/media\/([A-Za-z0-9_.-]+)\/([A-Za-z0-9_.-]+)\/([a-fA-F0-9]{40})$/,
    );
    if (method === 'GET' && mediaMatch) {
      const cookies = parseCookies(req);
      const session = openSessionCookie(cookies.lumestead_session, sessionSecret);
      if (!session || session.exp < Date.now() || !session.accessToken) {
        res.writeHead(401, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
        res.end(JSON.stringify({ error: 'unauthorized' }));
        return;
      }
      const [, owner, repo, sha] = mediaMatch;
      const targetUrl = `https://api.github.com/repos/${owner}/${repo}/git/blobs/${sha}`;
      if (!isAllowedUpstreamUrl(targetUrl)) {
        res.writeHead(400, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'blocked_upstream' }));
        return;
      }

      const upstream = await fetchImpl(targetUrl, {
        headers: {
          Authorization: `Bearer ${session.accessToken}`,
          Accept: 'application/vnd.github.raw+json',
          'User-Agent': 'Lumestead-ReadOnly-Preview/1.0',
          ...(req.headers.range ? { Range: String(req.headers.range) } : {}),
        },
      });
      const len = Number(upstream.headers.get('content-length') || 0);
      if (len > maxThumbBytes) {
        res.writeHead(413, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'preview_byte_cap_exceeded' }));
        return;
      }
      const buf = Buffer.from(await upstream.arrayBuffer());
      if (buf.byteLength > maxThumbBytes) {
        res.writeHead(413, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'preview_byte_cap_exceeded' }));
        return;
      }
      res.writeHead(upstream.status, {
        'Content-Type': upstream.headers.get('content-type') || 'application/octet-stream',
        'Cache-Control': 'private, no-store',
      });
      res.end(buf);
      return;
    }

    // Explicitly block any write method across the API surface
    if (method !== 'GET' && method !== 'HEAD') {
      res.writeHead(405, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: 'read_only_preview_no_writes' }));
      return;
    }

    res.writeHead(404, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'not_found' }));
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const port = Number(process.env.PORT || 8787);
  const server = createPreviewServer();
  server.listen(port, () => {
    process.stdout.write(`Lumestead read-only web preview listening on :${port}\n`);
  });
}
