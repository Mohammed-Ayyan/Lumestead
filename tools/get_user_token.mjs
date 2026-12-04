#!/usr/bin/env node
/**
 * Acquires a real GitHub App user token (`ghu_...` + optional `ghr_...`) via
 * Device Flow for live integration tests (`test/live/github_live_integration_test.dart`).
 *
 * Also probes GitHub's token refresh endpoint WITHOUT `client_secret` immediately
 * after authorization and reports REFRESH_WITHOUT_SECRET=OK|FAILED without printing secrets.
 *
 * Writes LUMESTEAD_LIVE_USER_TOKEN and LUMESTEAD_LIVE_REFRESH_TOKEN into `.env.local`.
 */

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const ENV_LOCAL_PATH = path.join(ROOT, '.env.local');

function parseEnvFile(filePath) {
  if (!fs.existsSync(filePath)) return {};
  const map = {};
  for (const raw of fs.readFileSync(filePath, 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq !== -1) map[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
  }
  return map;
}

function writeEnvMap(filePath, entries) {
  const lines = Object.entries(entries).map(([k, v]) => `${k}=${v ?? ''}`);
  fs.writeFileSync(filePath, lines.join('\n') + '\n', { encoding: 'utf8', mode: 0o600 });
}

function resolveMode(argv) {
  const eq = argv.find((a) => a.startsWith('--mode='));
  if (eq) return eq.slice(7).toLowerCase() === 'management' ? 'management' : 'readonly';
  const i = argv.indexOf('--mode');
  if (i !== -1 && argv[i + 1]) {
    return argv[i + 1].toLowerCase() === 'management' ? 'management' : 'readonly';
  }
  return 'readonly';
}

function resolveClientId(envLocal, mode) {
  const key = mode === 'management' ? 'LUMESTEAD_MANAGEMENT_CLIENT_ID' : 'LUMESTEAD_GITHUB_CLIENT_ID';
  if (process.env[key]) return process.env[key].trim();
  if (envLocal[key]) return envLocal[key].trim();
  for (const rel of ['env/flutter.local.json', 'env/flutter.official.json']) {
    const abs = path.join(ROOT, rel);
    if (fs.existsSync(abs)) {
      const json = JSON.parse(fs.readFileSync(abs, 'utf8'));
      if (json[key]) return String(json[key]).trim();
    }
  }
  return '';
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function main() {
  const mode = resolveMode(process.argv.slice(2));
  const isMgmt = mode === 'management';
  const envLocal = parseEnvFile(ENV_LOCAL_PATH);
  const clientId = resolveClientId(envLocal, mode);
  if (!clientId) {
    process.stderr.write(
      isMgmt
        ? 'Missing LUMESTEAD_MANAGEMENT_CLIENT_ID. Run `node tools/setup_github_app.mjs --mode management` first.\n'
        : 'Missing LUMESTEAD_GITHUB_CLIENT_ID. Run `.\\tools\\bootstrap.ps1 setup` first.\n',
    );
    process.exit(1);
  }

  const startResp = await fetch('https://github.com/login/device/code', {
    method: 'POST',
    headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
    body: JSON.stringify({ client_id: clientId }),
  });
  const startJson = await startResp.json();
  if (!startResp.ok || startJson.error) {
    process.stderr.write(`Device flow start failed (${startResp.status}): ${startJson.error_description || startJson.error || 'unknown'}\n`);
    process.exit(1);
  }

  process.stdout.write('\n=== Lumestead Live Test User Sign-In (Device Flow) ===\n');
  process.stdout.write(`1. Open:  ${startJson.verification_uri}\n`);
  process.stdout.write(`2. Enter: ${startJson.user_code}\n`);
  process.stdout.write('Waiting for authorization in browser...\n');

  let intervalSec = Number(startJson.interval || 5);
  const deadline = Date.now() + Number(startJson.expires_in || 900) * 1000;

  let tokenPayload = null;
  while (Date.now() < deadline) {
    await sleep(intervalSec * 1000);
    const pollResp = await fetch('https://github.com/login/oauth/access_token', {
      method: 'POST',
      headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
      body: JSON.stringify({
        client_id: clientId,
        device_code: startJson.device_code,
        grant_type: 'urn:ietf:params:oauth:grant-type:device_code',
      }),
    });
    const pollJson = await pollResp.json();
    if (pollJson.access_token) {
      tokenPayload = pollJson;
      break;
    }
    if (pollJson.error === 'slow_down') {
      intervalSec += 5;
    } else if (pollJson.error === 'authorization_pending') {
      continue;
    } else {
      process.stderr.write(`Authorization stopped: ${pollJson.error || 'unknown_error'}\n`);
      process.exit(1);
    }
  }

  if (!tokenPayload) {
    process.stderr.write('Device code timed out.\n');
    process.exit(1);
  }

  let activeToken = tokenPayload.access_token;
  let activeRefresh = tokenPayload.refresh_token || '';

  // Empirically test refresh without client_secret (Requirement C)
  let refreshOutcome = 'NO_REFRESH_TOKEN_ISSUED';
  if (activeRefresh) {
    const refreshResp = await fetch('https://github.com/login/oauth/access_token', {
      method: 'POST',
      headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
      body: JSON.stringify({
        client_id: clientId,
        grant_type: 'refresh_token',
        refresh_token: activeRefresh,
      }),
    });
    const refreshJson = await refreshResp.json();
    if (refreshResp.ok && refreshJson.access_token) {
      activeToken = refreshJson.access_token;
      activeRefresh = refreshJson.refresh_token || activeRefresh;
      refreshOutcome = 'OK (Device Flow refresh works without client_secret)';
    } else {
      refreshOutcome = `FAILED (${refreshJson.error || refreshResp.status}: ${refreshJson.error_description || 'rejected'})`;
    }
  }

  const nextEnv = {
    ...envLocal,
    ...(isMgmt
      ? {
          LUMESTEAD_MANAGEMENT_CLIENT_ID: clientId,
          LUMESTEAD_MANAGEMENT_LIVE_USER_TOKEN: activeToken,
        }
      : {
          LUMESTEAD_GITHUB_CLIENT_ID: clientId,
          LUMESTEAD_LIVE_USER_TOKEN: activeToken,
        }),
  };
  if (activeRefresh) {
    if (isMgmt) {
      nextEnv.LUMESTEAD_MANAGEMENT_LIVE_REFRESH_TOKEN = activeRefresh;
    } else {
      nextEnv.LUMESTEAD_LIVE_REFRESH_TOKEN = activeRefresh;
    }
  }
  writeEnvMap(ENV_LOCAL_PATH, nextEnv);

  const userResp = await fetch('https://api.github.com/user', {
    headers: { Authorization: `Bearer ${activeToken}`, 'User-Agent': 'Lumestead-Token/1.0' },
  });
  const userJson = userResp.ok ? await userResp.json() : {};
  process.stdout.write(`Signed in as @${userJson.login || 'unknown'} (saved cleanly to .env.local; tokens never printed).\n`);
  process.stdout.write(`REFRESH_WITHOUT_SECRET=${refreshOutcome}\n`);
}

main().catch((err) => {
  process.stderr.write(`Error: ${err?.message || String(err)}\n`);
  process.exit(1);
});
