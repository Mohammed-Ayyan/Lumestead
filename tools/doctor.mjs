#!/usr/bin/env node
/**
 * Lumestead environment, toolchain & GitHub App doctor.
 * Checks local env files, secret hygiene, Windows Developer Mode & VS C++ workload,
 * token validity, app installations, repo readability, and rate-limit quota.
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

function checkWindowsToolchain() {
  if (process.platform !== 'win32') return true;
  let winOk = true;

  if (ROOT.toLowerCase().includes('onedrive')) {
    process.stdout.write('[WARN] Repo path is inside OneDrive; Windows builds can hit file locks. Consider cloning to C:\\src\\lumestead.\n');
  }

  try {
    const devReg = execFileSync(
      'powershell',
      ['-NoProfile', '-Command', '(Get-ItemProperty -Path "HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\AppModelUnlock" -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense'],
      { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] },
    ).trim();
    if (devReg === '1') {
      process.stdout.write('[OK] Windows Developer Mode enabled\n');
    } else {
      process.stdout.write('[FAIL] Windows Developer Mode is OFF -> Fix: run `start ms-settings:developers` and turn Developer Mode ON\n');
      winOk = false;
    }
  } catch {
    process.stdout.write('[WARN] Could not verify Windows Developer Mode registry key.\n');
  }

  const vswhere = path.join(process.env['ProgramFiles(x86)'] || 'C:\\Program Files (x86)', 'Microsoft Visual Studio', 'Installer', 'vswhere.exe');
  if (fs.existsSync(vswhere)) {
    try {
      const found = execFileSync(
        vswhere,
        ['-latest', '-products', '*', '-requires', 'Microsoft.VisualStudio.Workload.NativeDesktop', '-property', 'installationPath'],
        { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] },
      ).trim();
      if (found) {
        process.stdout.write(`[OK] Visual Studio C++ Desktop workload installed (${found})\n`);
      } else {
        process.stdout.write('[FAIL] Visual Studio "Desktop development with C++" workload missing -> Fix: open Visual Studio Installer and add "Desktop development with C++"\n');
        winOk = false;
      }
    } catch {
      process.stdout.write('[WARN] vswhere check returned non-zero; verify Visual Studio C++ workload.\n');
    }
  } else {
    process.stdout.write('[WARN] Visual Studio Installer (vswhere.exe) not found.\n');
  }
  return winOk;
}

async function check() {
  let ok = true;
  const checkFile = (rel, required = true) => {
    const exists = fs.existsSync(path.join(ROOT, rel));
    process.stdout.write(`[${exists ? 'OK' : (required ? 'MISS' : 'WARN')}] ${rel}\n`);
    if (required && !exists) ok = false;
  };

  if (!checkWindowsToolchain()) ok = false;

  checkFile('.env.local', false);
  checkFile('env/flutter.official.json', true);
  checkFile('env/flutter.local.json', false);
  checkFile('env/web_auth.local.env', false);

  const envLocal = parseEnv(path.join(ROOT, '.env.local'));
  const pemRel = envLocal.GITHUB_APP_PRIVATE_KEY_PATH || 'env/lumestead-readonly.private-key.pem';
  checkFile(pemRel, false);

  // Verify public Flutter config files never contain secrets
  for (const cfgRel of ['env/flutter.official.json', 'env/flutter.local.json']) {
    const cfgPath = path.join(ROOT, cfgRel);
    if (!fs.existsSync(cfgPath)) continue;
    const cfg = JSON.parse(fs.readFileSync(cfgPath, 'utf8'));
    const forbiddenKeys = Object.keys(cfg).filter((k) =>
      k.includes('SECRET') || k.includes('PRIVATE_KEY') || k.includes('TOKEN'),
    );
    if (forbiddenKeys.length > 0) {
      process.stdout.write(`[FAIL] ${cfgRel} contains secret keys: ${forbiddenKeys.join(', ')}\n`);
      ok = false;
    } else {
      process.stdout.write(`[OK] ${cfgRel} contains public client configuration only\n`);
    }
  }

  for (const sensitive of ['.env.local', 'env/lumestead-readonly.private-key.pem', 'env/web_auth.local.env', 'env/flutter.local.json']) {
    try {
      execFileSync('git', ['check-ignore', '-q', sensitive], { cwd: ROOT });
      process.stdout.write(`[OK] gitignore covers ${sensitive}\n`);
    } catch {
      process.stdout.write(`[FAIL] gitignore does NOT cover ${sensitive}\n`);
      ok = false;
    }
  }

  // Prefer Device Flow GitHub App token (`LUMESTEAD_LIVE_USER_TOKEN`), fallback to PAT/gh
  let token = process.env.LUMESTEAD_LIVE_USER_TOKEN || envLocal.LUMESTEAD_LIVE_USER_TOKEN || '';
  let tokenKind = 'App User Token (Device Flow)';
  if (!token) {
    token = process.env.LUMESTEAD_TEST_GITHUB_TOKEN || envLocal.LUMESTEAD_TEST_GITHUB_TOKEN || '';
    tokenKind = 'PAT (use .\\tools\\bootstrap.ps1 get-user-token for /user/installations)';
  }
  if (!token) {
    try {
      token = execFileSync('gh', ['auth', 'token'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
      tokenKind = 'gh CLI';
    } catch {
      token = '';
    }
  }

  if (!token) {
    process.stdout.write('[WARN] No LUMESTEAD_LIVE_USER_TOKEN present; run `.\\tools\\bootstrap.ps1 get-user-token` to test live Device Flow.\n');
    process.exit(ok ? 0 : 1);
  }

  // Reuses same 6 checks as Settings -> Connection Check
  let uResp;
  try {
    uResp = await fetch('https://api.github.com/user', {
      headers: { Authorization: `Bearer ${token}`, 'User-Agent': 'Lumestead-Doctor/1.0' },
    });
    process.stdout.write('[OK] 1. Network reached api.github.com\n');
  } catch (err) {
    process.stdout.write(`[FAIL] 1. Network check failed: ${err?.message || err}\n`);
    process.exit(1);
  }

  if (!uResp.ok) {
    process.stdout.write(`[FAIL] 2. Token rejected (HTTP ${uResp.status}); run \`.\\tools\\bootstrap.ps1 get-user-token\`\n`);
    process.exit(1);
  }
  const u = await uResp.json();
  const rateRem = uResp.headers.get('x-ratelimit-remaining');
  const rateLim = uResp.headers.get('x-ratelimit-limit');
  process.stdout.write(`[OK] 2. Token valid for @${u.login} [${tokenKind}]\n`);

  const instResp = await fetch('https://api.github.com/user/installations', {
    headers: { Authorization: `Bearer ${token}`, Accept: 'application/vnd.github+json', 'User-Agent': 'Lumestead-Doctor/1.0' },
  });
  if (!instResp.ok) {
    process.stdout.write(`[WARN] 3. /user/installations HTTP ${instResp.status} -> Fix: run \`.\\tools\\bootstrap.ps1 get-user-token\` to replace PAT with Device Flow ghu_ user token.\n`);
  } else {
    const instJson = await instResp.json();
    const list = instJson.installations || [];
    const active = list.filter((i) => !i.suspended_at);
    const suspended = list.filter((i) => !!i.suspended_at);
    if (active.length === 0) {
      const slug = envLocal.LUMESTEAD_GITHUB_APP_SLUG || 'lumestead-readonly';
      process.stdout.write(`[FAIL] 3. No active app installations (${suspended.length} suspended) -> Fix: open https://github.com/apps/${slug}/installations/new\n`);
      ok = false;
    } else {
      process.stdout.write(`[OK] 3. App installed (${active.length} active, ${suspended.length} suspended)\n`);
    }

    let visibleCount = 0;
    let firstRepoFullName = null;
    for (const inst of active) {
      const rr = await fetch(`https://api.github.com/user/installations/${inst.id}/repositories?per_page=100`, {
        headers: { Authorization: `Bearer ${token}`, Accept: 'application/vnd.github+json', 'User-Agent': 'Lumestead-Doctor/1.0' },
      });
      if (rr.ok) {
        const rj = await rr.json();
        const repos = rj.repositories || [];
        visibleCount += repos.length;
        if (!firstRepoFullName && repos[0]?.full_name) firstRepoFullName = repos[0].full_name;
      }
    }
    const sso = instResp.headers.get('x-github-sso');
    process.stdout.write(`[${visibleCount > 0 ? 'OK' : 'WARN'}] 4. Repositories visible: ${visibleCount}${sso ? ` (SAML SSO header: ${sso})` : ''}\n`);

    if (firstRepoFullName) {
      const oneResp = await fetch(`https://api.github.com/repos/${firstRepoFullName}`, {
        headers: { Authorization: `Bearer ${token}`, Accept: 'application/vnd.github+json', 'User-Agent': 'Lumestead-Doctor/1.0' },
      });
      process.stdout.write(`[${oneResp.ok ? 'OK' : 'FAIL'}] 5. Sample repo readable (${firstRepoFullName}: HTTP ${oneResp.status})\n`);
      if (!oneResp.ok) ok = false;
    } else {
      process.stdout.write('[WARN] 5. Sample repo readable: skipped (no visible repositories)\n');
    }
  }

  process.stdout.write(`[OK] 6. GitHub API rate-limit remaining: ${rateRem}/${rateLim}\n`);
  process.exit(ok ? 0 : 1);
}

check();
