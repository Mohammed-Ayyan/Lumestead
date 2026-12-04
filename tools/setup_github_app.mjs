#!/usr/bin/env node
/**
 * One-command GitHub App Manifest registration for Lumestead (Read-Only App).
 *
 * Registers a least-privilege GitHub App (Metadata: read, Contents: read) used by:
 * - Native Lumestead (Windows / Android / iOS) via Device Flow (Client ID only)
 * - Hosted Read-Only Preview (`services/web_auth`) via Code+PKCE (Client Secret + Cookie Secret)
 *
 * Never prints secrets to stdout. Writes:
 *   - env/lumestead-readonly.private-key.pem (gitignored)
 *   - .env.local (gitignored)
 *   - env/web_auth.local.env (gitignored)
 *   - env/flutter.local.json (gitignored, safe public Client ID / URLs only)
 */

import crypto from 'node:crypto';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const ENV_DIR = path.join(ROOT, 'env');
fs.mkdirSync(ENV_DIR, { recursive: true });

function parseEnvFile(filePath) {
  if (!fs.existsSync(filePath)) return {};
  const out = {};
  for (const rawLine of fs.readFileSync(filePath, 'utf8').split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq === -1) continue;
    out[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
  }
  return out;
}

function writeEnvMap(filePath, entries) {
  const lines = Object.entries(entries).map(([k, v]) => `${k}=${v ?? ''}`);
  fs.writeFileSync(filePath, lines.join('\n') + '\n', { encoding: 'utf8', mode: 0o600 });
}

function openBrowser(url) {
  if (process.platform === 'win32') {
    spawn('cmd', ['/c', 'start', '', url], { detached: true, stdio: 'ignore' }).unref();
  } else if (process.platform === 'darwin') {
    spawn('open', [url], { detached: true, stdio: 'ignore' }).unref();
  } else {
    spawn('xdg-open', [url], { detached: true, stdio: 'ignore' }).unref();
  }
}

const args = process.argv.slice(2);
const suffixArg = args.find((a) => a.startsWith('--name='))?.slice(7);
const defaultSuffix = crypto.randomBytes(2).toString('hex');
const initialAppName = suffixArg || `Lumestead Read-Only ${defaultSuffix}`;
const webAuthPort = Number(process.env.PORT || 8787);
const webOrigin = process.env.ALLOWED_WEB_ORIGIN || 'http://localhost:8080';

let finished = false;
const expectedState = crypto.randomBytes(16).toString('hex');

const server = http.createServer(async (req, res) => {
  const reqUrl = new URL(req.url || '/', 'http://127.0.0.1');

  if (reqUrl.pathname === '/') {
    const port = server.address().port;
    const chosenName = reqUrl.searchParams.get('name') || initialAppName;
    const manifest = {
      name: chosenName,
      url: 'https://github.com/lumestead',
      hook_attributes: { url: `http://localhost:${webAuthPort}/webhooks/github`, active: false },
      redirect_url: `http://127.0.0.1:${port}/callback`,
      callback_urls: [`http://localhost:${webAuthPort}/auth/callback`],
      public: false,
      default_permissions: {
        metadata: 'read',
        contents: 'read',
      },
      default_events: [],
      request_oauth_on_install: true,
    };
    const manifestEscaped = JSON.stringify(manifest).replaceAll('&', '&amp;').replaceAll('"', '&quot;');
    const safeName = chosenName.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('"', '&quot;');

    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(`<!doctype html>
<html>
<head><meta charset="utf-8"><title>Lumestead GitHub App Setup</title>
<style>
  body { font-family: system-ui, sans-serif; background: #17191B; color: #F4F3EF; max-width: 640px; margin: 48px auto; padding: 24px; line-height: 1.5; }
  .card { background: #202326; border: 1px solid #353A3F; border-radius: 12px; padding: 24px; }
  input, button { font: inherit; padding: 10px 14px; border-radius: 8px; border: 1px solid #3E444A; }
  input { background: #17191B; color: #F4F3EF; width: 100%; box-sizing: border-box; margin: 8px 0 16px; }
  button { background: #A8D8B9; color: #17191B; font-weight: 600; cursor: pointer; border: none; }
  code { background: #292D30; padding: 2px 6px; border-radius: 4px; }
</style>
</head>
<body>
<div class="card">
  <h2>Create Lumestead Read-Only GitHub App</h2>
  <p>Registers a least-privilege GitHub App with <code>Metadata: read</code> and <code>Contents: read</code> only.</p>
  <form method="get" action="/">
    <label>App name (if taken on GitHub, change suffix and click Update Name first):</label>
    <input name="name" value="${safeName}" />
    <button type="submit" style="background:#292D30;color:#F4F3EF;">Update Name</button>
  </form>
  <hr style="border:none;border-top:1px solid #353A3F;margin:20px 0;">
  <form action="https://github.com/settings/apps/new?state=${expectedState}" method="post">
    <input type="hidden" name="manifest" value="${manifestEscaped}">
    <button type="submit">Create GitHub App on github.com</button>
  </form>
</div>
</body>
</html>`);
    return;
  }

  if (reqUrl.pathname === '/callback') {
    const code = reqUrl.searchParams.get('code');
    const state = reqUrl.searchParams.get('state');
    if (!code || (state && state !== expectedState)) {
      res.writeHead(400, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('Invalid manifest callback parameters. Return to http://127.0.0.1 and retry.');
      return;
    }

    const convResp = await fetch(`https://api.github.com/app-manifests/${encodeURIComponent(code)}/conversions`, {
      method: 'POST',
      headers: {
        Accept: 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'Lumestead-Setup/1.0',
      },
    });
    if (!convResp.ok) {
      const errText = await convResp.text();
      res.writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(`GitHub manifest conversion failed (${convResp.status}): ${errText}`);
      return;
    }

    const data = await convResp.json();
    const pemRel = 'env/lumestead-readonly.private-key.pem';
    const pemAbs = path.join(ROOT, pemRel);
    fs.writeFileSync(pemAbs, String(data.pem || ''), { encoding: 'utf8', mode: 0o600 });

    const existingLocal = parseEnvFile(path.join(ROOT, '.env.local'));
    const sessionSecret = existingLocal.SESSION_COOKIE_SECRET || crypto.randomBytes(32).toString('hex');

    const envLocal = {
      ...existingLocal,
      LUMESTEAD_APP_NAME: 'Lumestead',
      LUMESTEAD_BUNDLE_ID: 'app.lumestead.client',
      LUMESTEAD_GITHUB_CLIENT_ID: data.client_id,
      LUMESTEAD_GITHUB_APP_SLUG: data.slug,
      LUMESTEAD_GITHUB_AUTH_BROKER_URL: `http://localhost:${webAuthPort}`,
      LUMESTEAD_HOSTED_PREVIEW: existingLocal.LUMESTEAD_HOSTED_PREVIEW || 'false',
      GITHUB_APP_ID: String(data.id),
      GITHUB_CLIENT_ID: data.client_id,
      GITHUB_CLIENT_SECRET: data.client_secret,
      GITHUB_WEBHOOK_SECRET: data.webhook_secret || '',
      GITHUB_APP_PRIVATE_KEY_PATH: pemRel,
      SESSION_COOKIE_SECRET: sessionSecret,
      ALLOWED_WEB_ORIGIN: webOrigin,
      PREVIEW_MAX_ITEMS: '250',
      PREVIEW_MAX_THUMB_BYTES: '5242880',
    };
    writeEnvMap(path.join(ROOT, '.env.local'), envLocal);

    writeEnvMap(path.join(ENV_DIR, 'web_auth.local.env'), {
      PORT: String(webAuthPort),
      GITHUB_APP_ID: String(data.id),
      GITHUB_CLIENT_ID: data.client_id,
      GITHUB_CLIENT_SECRET: data.client_secret,
      SESSION_COOKIE_SECRET: sessionSecret,
      ALLOWED_WEB_ORIGIN: webOrigin,
      PREVIEW_MAX_ITEMS: '250',
      PREVIEW_MAX_THUMB_BYTES: '5242880',
    });

    // Safe public-only JSON for Flutter --dart-define-from-file (zero secrets)
    fs.writeFileSync(
      path.join(ENV_DIR, 'flutter.local.json'),
      JSON.stringify(
        {
          LUMESTEAD_APP_NAME: 'Lumestead',
          LUMESTEAD_BUNDLE_ID: 'app.lumestead.client',
          LUMESTEAD_GITHUB_CLIENT_ID: data.client_id,
          LUMESTEAD_GITHUB_APP_SLUG: data.slug,
          LUMESTEAD_GITHUB_AUTH_BROKER_URL: `http://localhost:${webAuthPort}`,
        },
        null,
        2,
      ) + '\n',
      'utf8',
    );

    const appSettingsUrl = `https://github.com/settings/apps/${data.slug}`;
    const appInstallUrl = `https://github.com/apps/${data.slug}/installations/new`;

    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(`<!doctype html><html><body style="font-family:system-ui;background:#17191B;color:#F4F3EF;max-width:640px;margin:48px auto;padding:24px;">
<h2>GitHub App Created: ${data.slug}</h2>
<p>Credentials saved locally (gitignored) without displaying secrets.</p>
<p><strong>Required final manual step:</strong> GitHub App Manifests do not expose the Device Flow checkbox. Open:</p>
<p><a style="color:#A8D8B9;" href="${appSettingsUrl}">${appSettingsUrl}</a></p>
<ul>
  <li>Tick <strong>Enable Device Flow</strong> and click <strong>Save changes</strong>.</li>
  <li>Verify <strong>Expire user authorization tokens</strong> is ticked (enabled by default).</li>
  <li>Then install the app on your test repositories at <a style="color:#A8D8B9;" href="${appInstallUrl}">${appInstallUrl}</a>.</li>
</ul>
<p>You may close this tab and return to your terminal.</p>
</body></html>`);

    process.stdout.write('\n=== Lumestead GitHub App Registered ===\n');
    process.stdout.write(`Slug:       ${data.slug}\n`);
    process.stdout.write(`App ID:     ${data.id}\n`);
    process.stdout.write(`Client ID:  ${data.client_id}\n`);
    process.stdout.write(`Saved to:   .env.local, env/web_auth.local.env, env/flutter.local.json, ${pemRel}\n`);
    process.stdout.write('\nIMPORTANT MANUAL SETTINGS REQUIRED (Manifest cannot toggle Device Flow):\n');
    process.stdout.write(`1. Open: ${appSettingsUrl}\n`);
    process.stdout.write('2. Under General -> Features, tick [x] Enable Device Flow and Save changes.\n');
    process.stdout.write('3. Verify [x] Expire user authorization tokens is enabled (8h tokens + 6mo refresh).\n');
    process.stdout.write(`4. Install the app on test repos only: ${appInstallUrl}\n`);

    finished = true;
    setTimeout(() => server.close(() => process.exit(0)), 400);
    return;
  }

  res.writeHead(404);
  res.end('Not found');
});

server.listen(0, '127.0.0.1', () => {
  const { port } = server.address();
  const localUrl = `http://127.0.0.1:${port}/`;
  process.stdout.write(`Manifest setup server listening at ${localUrl}\n`);
  process.stdout.write('Opening browser to start GitHub App creation (Ctrl+C to cancel)...\n');
  openBrowser(localUrl);
});

process.on('SIGINT', () => {
  if (!finished) server.close(() => process.exit(1));
});
