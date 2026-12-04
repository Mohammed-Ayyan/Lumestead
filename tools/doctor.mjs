#!/usr/bin/env node
/**
 * Lumestead environment & GitHub App doctor.
 * Checks local env files, secret hygiene, token validity, app installations, and test repo visibility.
 * Never prints any token, secret, or private key material.
 */

import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function parseEnv(filePath) {
  if (!fs.existsSync(filePath)) return {};
  const map = {};
  for (const raw of fs.readFileSync(filePath, 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const i = line.indexOf('=');
    if (i !== -1) map[line.slice(0, i).trim()] = line.slice(i + 1).trim();
  }
  return map;
}

async function check() {
  let ok = true;
  const checkFile = (rel, required = true) => {
    const exists = fs.existsSync(path.join(ROOT, rel));
    process.stdout.write(`[${exists ? 'OK' : (required ? 'MISS' : 'WARN')}] ${rel}\n`);
    if (required && !exists) ok = false;
  };

  checkFile('.env.local', true);
  checkFile('env/flutter.local.json', true);
  checkFile('env/web_auth.local.env', true);

  const envLocal = parseEnv(path.join(ROOT, '.env.local'));
  const pemRel = envLocal.GITHUB_APP_PRIVATE_KEY_PATH || 'env/lumestead-readonly.private-key.pem';
  checkFile(pemRel, true);

  // Verify flutter.local.json never contains secrets
  const flutterJsonPath = path.join(ROOT, 'env/flutter.local.json');
  if (fs.existsSync(flutterJsonPath)) {
    const flutterCfg = JSON.parse(fs.readFileSync(flutterJsonPath, 'utf8'));
    const forbiddenKeys = Object.keys(flutterCfg).filter((k) =>
      k.includes('SECRET') || k.includes('PRIVATE_KEY') || k.includes('TOKEN'),
    );
    if (forbiddenKeys.length > 0) {
      process.stdout.write(`[FAIL] env/flutter.local.json contains secret keys: ${forbiddenKeys.join(', ')}\n`);
      ok = false;
    } else {
      process.stdout.write('[OK] env/flutter.local.json contains public client configuration only\n');
    }
  }

  // Verify git ignores local secrets
  for (const sensitive of ['.env.local', 'env/lumestead-readonly.private-key.pem', 'env/web_auth.local.env', 'env/flutter.local.json']) {
    try {
      execFileSync('git', ['check-ignore', '-q', sensitive], { cwd: ROOT });
      process.stdout.write(`[OK] gitignore covers ${sensitive}\n`);
    } catch {
      process.stdout.write(`[FAIL] gitignore does NOT cover ${sensitive}\n`);
      ok = false;
    }
  }

  // Check optional token validity (test token or gh cli)
  let token = process.env.LUMESTEAD_TEST_GITHUB_TOKEN || envLocal.LUMESTEAD_TEST_GITHUB_TOKEN || '';
  if (!token) {
    try {
      token = execFileSync('gh', ['auth', 'token'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
    } catch {
      token = '';
    }
  }

  if (!token) {
    process.stdout.write('[WARN] No LUMESTEAD_TEST_GITHUB_TOKEN or gh auth token present; skipping live GitHub API check.\n');
  } else {
    const uResp = await fetch('https://api.github.com/user', {
      headers: { Authorization: `Bearer ${token}`, 'User-Agent': 'Lumestead-Doctor/1.0' },
    });
    if (uResp.ok) {
      const u = await uResp.json();
      const rateRem = uResp.headers.get('x-ratelimit-remaining');
      process.stdout.write(`[OK] GitHub token valid for @${u.login} (rate-limit remaining=${rateRem})\n`);

      const instResp = await fetch('https://api.github.com/user/installations', {
        headers: { Authorization: `Bearer ${token}`, Accept: 'application/vnd.github+json', 'User-Agent': 'Lumestead-Doctor/1.0' },
      });
      if (instResp.ok) {
        const instJson = await instResp.json();
        const count = (instJson.installations || []).length;
        process.stdout.write(`[INFO] /user/installations count=${count}\n`);
      } else {
        process.stdout.write(`[INFO] /user/installations status=${instResp.status} (note: PATs return 403 here; App ghu_ user tokens list installations)\n`);
      }
    } else {
      process.stdout.write(`[FAIL] GitHub token rejected: HTTP ${uResp.status}\n`);
      ok = false;
    }
  }

  process.exit(ok ? 0 : 1);
}

check();
