import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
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
const NO_STORE_CACHE = 'no-store, no-cache, must-revalidate, private';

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
      "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https://raw.githubusercontent.com; media-src 'self' blob: https://raw.githubusercontent.com; connect-src 'self' https://api.github.com https://raw.githubusercontent.com; frame-ancestors 'none'; object-src 'none'; base-uri 'self'",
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
      'ETag, X-RateLimit-Remaining, X-RateLimit-Limit, X-RateLimit-Reset, Retry-After, X-Lumestead-Budget-Notice',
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

function escapeHtml(text) {
  return String(text)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

export function buildLimitReachedHtml(downloadUrl) {
  const safeUrl = escapeHtml(downloadUrl);
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Lumestead — Demo limit reached this month</title>
  <style>
    body { margin: 0; font-family: system-ui, -apple-system, sans-serif; background: #17191B; color: #F4F3EF; display: grid; place-items: center; min-height: 100vh; padding: 24px; }
    main { max-width: 560px; background: #202326; border: 1px solid #32373C; border-radius: 16px; padding: 32px; }
    h1 { margin: 0 0 12px; font-size: 24px; }
    p { margin: 0 0 20px; color: #A5AAAD; line-height: 1.5; }
    .links { display: flex; flex-wrap: wrap; gap: 12px; }
    a { display: inline-block; padding: 10px 16px; border-radius: 10px; text-decoration: none; font-weight: 600; background: #A8D8B9; color: #17191B; }
    a.secondary { background: #292D30; color: #F4F3EF; border: 1px solid #32373C; }
  </style>
</head>
<body>
  <main>
    <h1>Demo limit reached this month. Download the app</h1>
    <p>The hosted private-repository proxy has reached its monthly bandwidth allowance for this calendar month. Install the Lumestead desktop or Android app to connect straight to your GitHub repositories with no proxy limits.</p>
    <div class="links">
      <a href="${safeUrl}">Download Windows Installer (.exe)</a>
      <a class="secondary" href="${safeUrl}">Download Android APK</a>
    </div>
  </main>
</body>
</html>`;
}

/**
 * Creates the Lumestead read-only auth + stateless proxy server.
 * By design, NO write endpoints (POST/PUT/PATCH/DELETE to GitHub) exist,
 * no media bytes are cached, and monthly/daily egress budgets are enforced.
 */
export function createPreviewServer({
  clientId = process.env.GITHUB_CLIENT_ID || '',
  clientSecret = process.env.GITHUB_CLIENT_SECRET || '',
  sessionSecret = process.env.SESSION_COOKIE_SECRET || crypto.randomBytes(32).toString('hex'),
  allowedOrigin = process.env.ALLOWED_WEB_ORIGIN || 'http://localhost:8080',
  maxItems = Number(process.env.PREVIEW_MAX_ITEMS || 250),
  maxThumbBytes = Number(process.env.PREVIEW_MAX_THUMB_BYTES || 5 * 1024 * 1024),
  demoMonthlyBytes = Number(process.env.DEMO_MONTHLY_BYTES || 10 * 1024 * 1024 * 1024),
  dailyIpBytes = Number(process.env.PREVIEW_DAILY_IP_BYTES || 500 * 1024 * 1024),
  dailyUserBytes = Number(process.env.PREVIEW_DAILY_USER_BYTES || 250 * 1024 * 1024),
  usageStatePath = process.env.USAGE_STATE_PATH || '',
  downloadAppUrl = process.env.DOWNLOAD_APP_URL || 'https://github.com/lumestead/lumestead/releases',
  rateLimitMaxPerMinute = Number(process.env.PREVIEW_RATE_LIMIT_PER_MIN || 120),
  nowFn = Date.now,
  fetchImpl = globalThis.fetch,
} = {}) {
  const pendingStates = new Map();
  const ipBuckets = new Map();

  let usageState = {
    month: currentMonth(),
    usedBytes: 0,
    day: currentDay(),
    dailyIp: {},
    dailyUser: {},
  };

  function currentMonth() {
    return new Date(nowFn()).toISOString().slice(0, 7);
  }

  function currentDay() {
    return new Date(nowFn()).toISOString().slice(0, 10);
  }

  function loadPersistedUsage() {
    if (!usageStatePath) return;
    try {
      if (fs.existsSync(usageStatePath)) {
        const parsed = JSON.parse(fs.readFileSync(usageStatePath, 'utf8'));
        if (parsed && typeof parsed === 'object') {
          usageState = {
            month: typeof parsed.month === 'string' ? parsed.month : currentMonth(),
            usedBytes: Number(parsed.usedBytes || 0),
            day: typeof parsed.day === 'string' ? parsed.day : currentDay(),
            dailyIp: parsed.dailyIp && typeof parsed.dailyIp === 'object' ? parsed.dailyIp : {},
            dailyUser: parsed.dailyUser && typeof parsed.dailyUser === 'object' ? parsed.dailyUser : {},
          };
        }
      }
    } catch {
      // Ignore corrupt persisted file and roll clean state
    }
  }

  function savePersistedUsage() {
    if (!usageStatePath) return;
    try {
      fs.mkdirSync(path.dirname(usageStatePath), { recursive: true });
      const tmp = `${usageStatePath}.tmp`;
      fs.writeFileSync(tmp, JSON.stringify(usageState), 'utf8');
      fs.renameSync(tmp, usageStatePath);
    } catch {
      // Best-effort persistence
    }
  }

  function rollCalendarWindows() {
    const m = currentMonth();
    const d = currentDay();
    let changed = false;
    if (usageState.month !== m) {
      usageState.month = m;
      usageState.usedBytes = 0;
      changed = true;
    }
    if (usageState.day !== d) {
      usageState.day = d;
      usageState.dailyIp = {};
      usageState.dailyUser = {};
      changed = true;
    }
    if (changed) savePersistedUsage();
  }

  function getBudgetSnapshot() {
    rollCalendarWindows();
    const ratio = demoMonthlyBytes > 0 ? usageState.usedBytes / demoMonthlyBytes : 0;
    const status =
      usageState.usedBytes >= demoMonthlyBytes
        ? 'exceeded'
        : ratio >= 0.8
          ? 'warning'
          : 'ok';
    return {
      month: usageState.month,
      usedBytes: usageState.usedBytes,
      limitBytes: demoMonthlyBytes,
      ratio: Number(ratio.toFixed(4)),
      status,
      downloadUrl: downloadAppUrl,
    };
  }

  function recordBytes(ip, userHash, bytes) {
    rollCalendarWindows();
    const n = Math.max(0, Number(bytes) || 0);
    usageState.usedBytes += n;
    usageState.dailyIp[ip] = (usageState.dailyIp[ip] || 0) + n;
    if (userHash) {
      usageState.dailyUser[userHash] = (usageState.dailyUser[userHash] || 0) + n;
    }
    savePersistedUsage();
  }

  function hashUser(token) {
    return crypto.createHash('sha256').update(String(token)).digest('hex').slice(0, 16);
  }

  loadPersistedUsage();
  rollCalendarWindows();

  function checkRateLimit(ip) {
    const now = nowFn();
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

    const budget = getBudgetSnapshot();
    if (budget.status === 'warning') {
      res.setHeader('X-Lumestead-Budget-Notice', 'warning-80pct');
    } else if (budget.status === 'exceeded') {
      res.setHeader('X-Lumestead-Budget-Notice', 'exceeded-100pct');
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

    if (method === 'GET' && (url.pathname === '/limit' || url.pathname === '/preview-limit')) {
      res.writeHead(budget.status === 'exceeded' ? 503 : 200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': NO_STORE_CACHE,
        Pragma: 'no-cache',
      });
      res.end(buildLimitReachedHtml(downloadAppUrl));
      return;
    }

    if (method === 'GET' && url.pathname === '/healthz') {
      res.writeHead(200, {
        'Content-Type': 'application/json',
        'Cache-Control': NO_STORE_CACHE,
        Pragma: 'no-cache',
      });
      res.end(JSON.stringify({ ok: true, mode: 'read_only_preview', maxItems, budget }));
      return;
    }

    if (method === 'GET' && url.pathname === '/auth/session') {
      const cookies = parseCookies(req);
      const session = openSessionCookie(cookies.lumestead_session, sessionSecret);
      const authenticated = Boolean(session && session.exp > nowFn() && session.accessToken);
      res.writeHead(200, {
        'Content-Type': 'application/json',
        'Cache-Control': NO_STORE_CACHE,
        Pragma: 'no-cache',
      });
      res.end(JSON.stringify({ authenticated, mode: 'read_only_preview', budget }));
      return;
    }

    if (method === 'GET' && url.pathname === '/auth/login') {
      if (budget.status === 'exceeded') {
        const wantsHtml = (req.headers.accept || '').includes('text/html');
        if (wantsHtml) {
          res.writeHead(503, {
            'Content-Type': 'text/html; charset=utf-8',
            'Cache-Control': NO_STORE_CACHE,
          });
          res.end(buildLimitReachedHtml(downloadAppUrl));
          return;
        }
        res.writeHead(503, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
        res.end(JSON.stringify({
          error: 'monthly_budget_exceeded',
          message: 'Demo limit reached this month. Download the app',
          downloadUrl: downloadAppUrl,
          budget,
        }));
        return;
      }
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
      pendingStates.set(state, { verifier, nextUrl, expiresAt: nowFn() + 600_000 });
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
      if (!pending || pending.expiresAt < nowFn() || !code) {
        res.writeHead(400, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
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
        res.writeHead(401, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
        res.end(JSON.stringify({ error: 'token_exchange_failed' }));
        return;
      }

      const sealed = sealSessionCookie(
        {
          accessToken: tokenJson.access_token,
          exp: nowFn() + Number(tokenJson.expires_in || 28800) * 1000,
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
        'Cache-Control': NO_STORE_CACHE,
        'Set-Cookie': 'lumestead_session=; HttpOnly; Secure; SameSite=Lax; Path=/; Max-Age=0',
      });
      res.end(JSON.stringify({ disconnected: true }));
      return;
    }

    function sendMonthlyLimitBlocked(acceptHeader = '') {
      if (acceptHeader.includes('text/html')) {
        res.writeHead(503, {
          'Content-Type': 'text/html; charset=utf-8',
          'Cache-Control': NO_STORE_CACHE,
        });
        res.end(buildLimitReachedHtml(downloadAppUrl));
        return;
      }
      res.writeHead(503, {
        'Content-Type': 'application/json',
        'Cache-Control': NO_STORE_CACHE,
      });
      res.end(JSON.stringify({
        error: 'monthly_budget_exceeded',
        message: 'Demo limit reached this month. Download the app',
        downloadUrl: downloadAppUrl,
        budget,
      }));
    }

    function checkDailyQuotas(userHash) {
      if ((usageState.dailyIp[ip] || 0) >= dailyIpBytes) {
        res.writeHead(429, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
        res.end(JSON.stringify({ error: 'daily_quota_exceeded', scope: 'ip' }));
        return false;
      }
      if (userHash && (usageState.dailyUser[userHash] || 0) >= dailyUserBytes) {
        res.writeHead(429, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
        res.end(JSON.stringify({ error: 'daily_quota_exceeded', scope: 'user' }));
        return false;
      }
      return true;
    }

    // Strict allow-listed read-only GitHub REST proxy: /api/github/*
    if (method === 'GET' && url.pathname.startsWith('/api/github/')) {
      if (budget.status === 'exceeded') {
        sendMonthlyLimitBlocked(req.headers.accept || '');
        return;
      }
      const cookies = parseCookies(req);
      const session = openSessionCookie(cookies.lumestead_session, sessionSecret);
      if (!session || session.exp < nowFn() || !session.accessToken) {
        res.writeHead(401, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
        res.end(JSON.stringify({ error: 'unauthorized' }));
        return;
      }
      const userHash = hashUser(session.accessToken);
      if (!checkDailyQuotas(userHash)) return;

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
      const rawBuf = Buffer.from(await upstream.arrayBuffer());
      recordBytes(ip, userHash, rawBuf.byteLength);
      const updatedBudget = getBudgetSnapshot();
      const outHeaders = {
        'Content-Type': upstream.headers.get('content-type') || 'application/json',
        'Cache-Control': NO_STORE_CACHE,
        Pragma: 'no-cache',
        ...(updatedBudget.status === 'warning'
          ? { 'X-Lumestead-Budget-Notice': 'warning-80pct' }
          : updatedBudget.status === 'exceeded'
            ? { 'X-Lumestead-Budget-Notice': 'exceeded-100pct' }
            : {}),
      };
      for (const h of ['etag', 'x-ratelimit-remaining', 'x-ratelimit-limit', 'x-ratelimit-reset', 'retry-after']) {
        const val = upstream.headers.get(h);
        if (val) outHeaders[h] = val;
      }
      res.writeHead(upstream.status, outHeaders);
      res.end(rawBuf);
      return;
    }

    // Strict allow-listed stateless read-only media proxy: /api/media/:owner/:repo/:sha
    const mediaMatch = url.pathname.match(
      /^\/api\/media\/([A-Za-z0-9_.-]+)\/([A-Za-z0-9_.-]+)\/([a-fA-F0-9]{40})$/,
    );
    if (method === 'GET' && mediaMatch) {
      if (budget.status === 'exceeded') {
        sendMonthlyLimitBlocked(req.headers.accept || '');
        return;
      }
      const cookies = parseCookies(req);
      const session = openSessionCookie(cookies.lumestead_session, sessionSecret);
      if (!session || session.exp < nowFn() || !session.accessToken) {
        res.writeHead(401, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
        res.end(JSON.stringify({ error: 'unauthorized' }));
        return;
      }
      const userHash = hashUser(session.accessToken);
      if (!checkDailyQuotas(userHash)) return;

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
        res.writeHead(413, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
        res.end(JSON.stringify({ error: 'preview_byte_cap_exceeded' }));
        return;
      }
      const buf = Buffer.from(await upstream.arrayBuffer());
      if (buf.byteLength > maxThumbBytes) {
        res.writeHead(413, { 'Content-Type': 'application/json', 'Cache-Control': NO_STORE_CACHE });
        res.end(JSON.stringify({ error: 'preview_byte_cap_exceeded' }));
        return;
      }
      recordBytes(ip, userHash, buf.byteLength);
      const updatedBudget = getBudgetSnapshot();
      res.writeHead(upstream.status, {
        'Content-Type': upstream.headers.get('content-type') || 'application/octet-stream',
        'Cache-Control': NO_STORE_CACHE,
        Pragma: 'no-cache',
        ...(updatedBudget.status === 'warning'
          ? { 'X-Lumestead-Budget-Notice': 'warning-80pct' }
          : updatedBudget.status === 'exceeded'
            ? { 'X-Lumestead-Budget-Notice': 'exceeded-100pct' }
            : {}),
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
