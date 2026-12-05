#!/usr/bin/env node
/**
 * Creates and seeds the public CC0 demo repository (`lumestead-demo-photos`)
 * from `tools/seed_assets/` using GitHub's REST + Git Data API.
 *
 * Usage:
 *   GITHUB_TOKEN=<pat_with_public_repo> node tools/create_demo_repo.mjs --owner <owner> --repo lumestead-demo-photos
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const seedDir = path.join(rootDir, 'tools', 'seed_assets');

function parseArgs(argv) {
  const args = { owner: '', repo: 'lumestead-demo-photos', branch: 'main', dryRun: false };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--owner' && argv[i + 1]) args.owner = argv[++i];
    else if (argv[i] === '--repo' && argv[i + 1]) args.repo = argv[++i];
    else if (argv[i] === '--branch' && argv[i + 1]) args.branch = argv[++i];
    else if (argv[i] === '--dry-run') args.dryRun = true;
  }
  return args;
}

function collectSeedFiles() {
  const files = [];
  const photosDir = path.join(seedDir, 'photos');
  if (fs.existsSync(photosDir)) {
    for (const f of fs.readdirSync(photosDir).sort()) {
      const full = path.join(photosDir, f);
      if (fs.statSync(full).isFile()) files.push({ repoPath: `photos/${f}`, full });
    }
  }
  const videosDir = path.join(seedDir, 'videos');
  if (fs.existsSync(videosDir)) {
    for (const f of fs.readdirSync(videosDir).sort()) {
      const full = path.join(videosDir, f);
      if (fs.statSync(full).isFile()) files.push({ repoPath: `videos/${f}`, full });
    }
  }
  for (const name of ['LICENSES.md', 'demo_catalog.json']) {
    const full = path.join(seedDir, name);
    if (fs.existsSync(full)) files.push({ repoPath: name, full });
  }
  return files;
}

async function gh(token, method, apiPath, body) {
  const resp = await fetch(`https://api.github.com${apiPath}`, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      Accept: 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': 'Lumestead-Demo-Seeder/1.0',
      ...(body ? { 'Content-Type': 'application/json' } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await resp.text();
  return { status: resp.status, json: text ? JSON.parse(text) : null };
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const files = collectSeedFiles();
  if (files.length === 0) {
    console.error('No seed files found under tools/seed_assets');
    process.exit(1);
  }

  const token = (process.env.GITHUB_TOKEN || '').trim();
  if (args.dryRun || !token || !args.owner) {
    console.log(JSON.stringify({
      mode: args.dryRun ? 'dry-run' : 'instructions',
      repo: `${args.owner || '<owner>'}/${args.repo}`,
      fileCount: files.length,
      totalBytes: files.reduce((acc, f) => acc + fs.statSync(f.full).size, 0),
    }, null, 2));
    if (!token && !args.dryRun) {
      console.error('Set GITHUB_TOKEN and --owner <github-login-or-org> to create and seed the public CC0 repository.');
      process.exit(2);
    }
    return;
  }

  const check = await gh(token, 'GET', `/repos/${args.owner}/${args.repo}`);
  if (check.status === 404) {
    const me = await gh(token, 'GET', '/user');
    const isUser = me.status === 200 && me.json?.login?.toLowerCase() === args.owner.toLowerCase();
    const createEndpoint = isUser ? '/user/repos' : `/orgs/${args.owner}/repos`;
    const created = await gh(token, 'POST', createEndpoint, {
      name: args.repo,
      description: 'Public CC0 photography & clip demo library for Lumestead Web Preview (direct browser CORS reads).',
      private: false,
      auto_init: true,
    });
    if (created.status < 200 || created.status >= 300) {
      throw new Error(`Repo creation failed (${created.status}): ${JSON.stringify(created.json)}`);
    }
  } else if (check.status !== 200) {
    throw new Error(`Repo lookup failed (${check.status})`);
  }

  const ref = await gh(token, 'GET', `/repos/${args.owner}/${args.repo}/git/ref/heads/${args.branch}`);
  if (ref.status !== 200) {
    throw new Error(`Branch ${args.branch} lookup failed (${ref.status})`);
  }
  const headSha = ref.json.object.sha;
  const commit = await gh(token, 'GET', `/repos/${args.owner}/${args.repo}/git/commits/${headSha}`);
  const baseTreeSha = commit.json.tree.sha;

  const treeEntries = [];
  for (const f of files) {
    const content = fs.readFileSync(f.full).toString('base64');
    const blob = await gh(token, 'POST', `/repos/${args.owner}/${args.repo}/git/blobs`, {
      content,
      encoding: 'base64',
    });
    if (blob.status !== 201) {
      throw new Error(`Blob upload failed for ${f.repoPath} (${blob.status})`);
    }
    treeEntries.push({
      path: f.repoPath,
      mode: '100644',
      type: 'blob',
      sha: blob.json.sha,
    });
  }

  const tree = await gh(token, 'POST', `/repos/${args.owner}/${args.repo}/git/trees`, {
    base_tree: baseTreeSha,
    tree: treeEntries,
  });
  if (tree.status !== 201) {
    throw new Error(`Tree creation failed (${tree.status})`);
  }

  const newCommit = await gh(token, 'POST', `/repos/${args.owner}/${args.repo}/git/commits`, {
    message: 'Seed Lumestead public CC0 demo library',
    tree: tree.json.sha,
    parents: [headSha],
  });
  if (newCommit.status !== 201) {
    throw new Error(`Commit creation failed (${newCommit.status})`);
  }

  const updated = await gh(token, 'PATCH', `/repos/${args.owner}/${args.repo}/git/refs/heads/${args.branch}`, {
    sha: newCommit.json.sha,
    force: false,
  });
  if (updated.status !== 200) {
    throw new Error(`Ref update failed (${updated.status})`);
  }

  console.log(`Seeded https://github.com/${args.owner}/${args.repo} (${files.length} files on ${args.branch}).`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
