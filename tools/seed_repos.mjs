#!/usr/bin/env node
/**
 * Creates and seeds isolated Lumestead test repositories:
 *   - lumestead-test-private (private)
 *   - lumestead-test-public  (public)
 *   - lumestead-test-large   (private, ~5,000 tiny valid WebP images for tree-scan/scroll)
 *
 * Uses `gh auth token` if `gh` CLI is logged in, OR `LUMESTEAD_TEST_GITHUB_TOKEN` in `.env.local`.
 * Never touches any other repositories, and never prints tokens.
 */

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SEED_DIR = path.join(ROOT, 'tools', 'seed_assets');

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

function getAuthToken() {
  const envLocal = parseEnv(path.join(ROOT, '.env.local'));
  const token = process.env.LUMESTEAD_TEST_GITHUB_TOKEN || envLocal.LUMESTEAD_TEST_GITHUB_TOKEN || '';
  if (token) return token;
  try {
    return execFileSync('gh', ['auth', 'token'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
  } catch {
    return '';
  }
}

async function ghApi(token, method, apiPath, body) {
  const resp = await fetch(`https://api.github.com${apiPath}`, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      Accept: 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': 'Lumestead-Seed/1.0',
      ...(body ? { 'Content-Type': 'application/json' } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await resp.text();
  return { status: resp.status, json: text ? JSON.parse(text) : {} };
}

async function ensureRepo(token, owner, name, isPrivate, description) {
  const check = await ghApi(token, 'GET', `/repos/${owner}/${name}`);
  if (check.status === 200) {
    process.stdout.write(`Repo exists: ${owner}/${name} (private=${check.json.private})\n`);
    return check.json;
  }
  const created = await ghApi(token, 'POST', '/user/repos', {
    name,
    private: isPrivate,
    description,
    auto_init: false,
  });
  if (created.status < 200 || created.status >= 300) {
    throw new Error(`Failed creating ${owner}/${name}: HTTP ${created.status}`);
  }
  process.stdout.write(`Created repo: ${owner}/${name} (private=${isPrivate})\n`);
  return created.json;
}

function runGit(cwd, args, token) {
  // Pass credentials via transient GIT_ASKPASS helper or header in config without logging URL tokens
  const extraEnv = { ...process.env };
  if (token && args[0] === 'push') {
    const basic = Buffer.from(`x-access-token:${token}`).toString('base64');
    return execFileSync(
      'git',
      ['-c', `http.https://github.com/.extraheader=AUTHORIZATION: basic ${basic}`, ...args],
      { cwd, stdio: 'pipe', env: extraEnv },
    );
  }
  return execFileSync('git', args, { cwd, stdio: 'pipe', env: extraEnv });
}

function seedMediaWorkdir(dir, token, owner, repoName) {
  fs.rmSync(dir, { recursive: true, force: true });
  fs.mkdirSync(dir, { recursive: true });

  runGit(dir, ['init', '-b', 'main']);
  runGit(dir, ['config', 'user.name', 'Lumestead Seed']);
  runGit(dir, ['config', 'user.email', 'seed@lumestead.local']);

  const photosDir = path.join(SEED_DIR, 'photos');
  const photos = fs.readdirSync(photosDir).filter((f) => f.endsWith('.jpg')).sort().slice(0, 12);

  // Nested folders + ASCII + space + unicode filenames
  const nestedA = path.join(dir, '2025', '08 Coastal Trip');
  const nestedB = path.join(dir, '2026', '東京 Night Walk');
  const nestedC = path.join(dir, 'clips');
  const nestedHeic = path.join(dir, 'raw-mobile');
  fs.mkdirSync(nestedA, { recursive: true });
  fs.mkdirSync(nestedB, { recursive: true });
  fs.mkdirSync(nestedC, { recursive: true });
  fs.mkdirSync(nestedHeic, { recursive: true });

  photos.forEach((file, i) => {
    const src = path.join(photosDir, file);
    if (i === 0) {
      fs.copyFileSync(src, path.join(nestedA, 'café harbour view (1).jpg'));
    } else if (i === 1) {
      fs.copyFileSync(src, path.join(nestedB, '東京_twilight_walk.jpg'));
    } else if (i < 6) {
      fs.copyFileSync(src, path.join(nestedA, file));
    } else {
      fs.copyFileSync(src, path.join(dir, file));
    }
  });

  const heicSrc = path.join(SEED_DIR, 'samples', 'sample_photo.heic');
  if (fs.existsSync(heicSrc)) {
    fs.copyFileSync(heicSrc, path.join(nestedHeic, 'iphone sample (test).heic'));
  }

  const clipSrc = path.join(SEED_DIR, 'videos', 'lumestead_clip_01.mp4');
  if (fs.existsSync(clipSrc)) {
    fs.copyFileSync(clipSrc, path.join(nestedC, 'aegean clouds timelapse.mp4'));
  }

  fs.writeFileSync(
    path.join(dir, 'README.md'),
    `# ${repoName}\n\nLumestead Phase 2 test repository seeded from tools/seed_assets/.\n`,
  );

  runGit(dir, ['add', '-A']);
  runGit(dir, ['commit', '-m', 'seed: populate test media with nested, unicode, spaces, HEIC, and video']);
  runGit(dir, ['remote', 'add', 'origin', `https://github.com/${owner}/${repoName}.git`]);
  runGit(dir, ['push', '-u', 'origin', 'main', '--force'], token);
  process.stdout.write(`Seeded ${owner}/${repoName} (${photos.length} photos + HEIC + MP4)\n`);
}

function seedLargeRepo(dir, token, owner, repoName, count = 5000) {
  fs.rmSync(dir, { recursive: true, force: true });
  fs.mkdirSync(dir, { recursive: true });

  runGit(dir, ['init', '-b', 'main']);
  runGit(dir, ['config', 'user.name', 'Lumestead Seed']);
  runGit(dir, ['config', 'user.email', 'seed@lumestead.local']);

  // Valid minimal 1x1 lossless WebP (36 bytes) varied with harmless trailing byte chunk so blob SHAs are unique
  const baseWebp = Buffer.from(
    '524946461c000000574542505650384c0f0000002f0000001088880800000000',
    'hex',
  );

  for (let i = 0; i < count; i++) {
    const shard = String(Math.floor(i / 250)).padStart(2, '0');
    const folder = path.join(dir, `batch_${shard}`);
    if (i % 250 === 0) fs.mkdirSync(folder, { recursive: true });
    const uniqueTag = Buffer.from(`#${String(i).padStart(4, '0')}`, 'ascii');
    const bytes = Buffer.concat([baseWebp, uniqueTag]);
    bytes.writeUInt32LE(bytes.length - 8, 4);
    fs.writeFileSync(path.join(folder, `tiny_${String(i).padStart(4, '0')}.webp`), bytes);
  }

  runGit(dir, ['add', '-A']);
  runGit(dir, ['commit', '-m', `seed: ${count} tiny WebP fixtures for large tree traversal testing`]);
  runGit(dir, ['remote', 'add', 'origin', `https://github.com/${owner}/${repoName}.git`]);
  runGit(dir, ['push', '-u', 'origin', 'main', '--force'], token);
  process.stdout.write(`Seeded ${owner}/${repoName} with ${count} images\n`);
}

async function main() {
  const token = getAuthToken();
  if (!token) {
    process.stderr.write(
      'No seed token found. Run `gh auth login` OR set LUMESTEAD_TEST_GITHUB_TOKEN in .env.local.\n',
    );
    process.exit(1);
  }

  const userResp = await ghApi(token, 'GET', '/user');
  if (userResp.status !== 200 || !userResp.json.login) {
    process.stderr.write(`GitHub token check failed: HTTP ${userResp.status}\n`);
    process.exit(1);
  }
  const owner = userResp.json.login;
  process.stdout.write(`Authenticated as @${owner}\n`);

  await ensureRepo(token, owner, 'lumestead-test-private', true, 'Lumestead Phase 2 private media test repository');
  await ensureRepo(token, owner, 'lumestead-test-public', false, 'Lumestead Phase 2 public media test repository');
  await ensureRepo(token, owner, 'lumestead-test-large', true, 'Lumestead Phase 2 5000-image large tree test repository');

  const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'lumestead-seed-'));
  try {
    seedMediaWorkdir(path.join(tmpRoot, 'priv'), token, owner, 'lumestead-test-private');
    seedMediaWorkdir(path.join(tmpRoot, 'pub'), token, owner, 'lumestead-test-public');
    seedLargeRepo(path.join(tmpRoot, 'large'), token, owner, 'lumestead-test-large', 5000);
  } finally {
    fs.rmSync(tmpRoot, { recursive: true, force: true });
  }

  // Record repo slugs (never token!) in .env.local if present
  const envPath = path.join(ROOT, '.env.local');
  const existing = parseEnv(envPath);
  existing.LUMESTEAD_TEST_PRIVATE_REPO = `${owner}/lumestead-test-private`;
  existing.LUMESTEAD_TEST_PUBLIC_REPO = `${owner}/lumestead-test-public`;
  existing.LUMESTEAD_TEST_LARGE_REPO = `${owner}/lumestead-test-large`;
  const lines = Object.entries(existing).map(([k, v]) => `${k}=${v ?? ''}`);
  fs.writeFileSync(envPath, lines.join('\n') + '\n', { encoding: 'utf8', mode: 0o600 });

  process.stdout.write('Updated .env.local with test repository names (no secrets printed).\n');
}

main().catch((err) => {
  process.stderr.write(`${err.message}\n`);
  process.exit(1);
});
