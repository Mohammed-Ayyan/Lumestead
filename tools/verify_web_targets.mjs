// Pure Node 22 verifier for Lumestead Hosted Web Read-Only Preview (WASM & JS fallback)
// across Google Chrome and Microsoft Edge via real CDP WebSocket sessions + live web_auth proxy.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { createPreviewServer, sealSessionCookie } from '../services/web_auth/src/server.mjs';

const mode = process.argv[2] === 'js' ? 'js' : 'wasm';
const repoRoot = process.cwd();
const webBuildDir = path.join(repoRoot, 'build', 'web');
const evidenceDir = path.join(repoRoot, 'docs', 'development', 'evidence', 'web');
fs.mkdirSync(evidenceDir, { recursive: true });

if (!fs.existsSync(path.join(webBuildDir, 'index.html'))) {
  throw new Error(`Missing ${webBuildDir}/index.html. Run flutter build web first.`);
}

// 1. Verify build/web contains zero secret patterns or Management Mode write UI strings
const forbiddenRe = /(gh[pousr]_[A-Za-z0-9_]{12,}|github_pat_[A-Za-z0-9_]{16,}|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|\/enable-editing)/;
function scanDir(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      scanDir(full);
    } else if (/\.(js|mjs|html|json|wasm|css|txt)$/i.test(entry.name)) {
      const content = fs.readFileSync(full, 'utf8');
      const m = content.match(forbiddenRe);
      if (m) {
        throw new Error(`Forbidden string "${m[0]}" leaked into web bundle: ${full}`);
      }
    }
  }
}
scanDir(webBuildDir);
console.log(`[${mode}] Bundle hygiene scan clean (${webBuildDir}).`);

const mimeTypes = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.frag': 'text/plain; charset=utf-8',
};

// 2. Start live stateless web_auth proxy + reverse-proxying static server
const sessionSecret = '0123456789abcdef0123456789abcdef';
const authProxy = createPreviewServer({
  clientId: 'Iv_web_verify_ro',
  clientSecret: 'verify_secret_not_real',
  sessionSecret,
  allowedOrigin: 'http://127.0.0.1',
});

await new Promise((r) => authProxy.listen(0, '127.0.0.1', r));
const proxyPort = authProxy.address().port;

const staticServer = http.createServer(async (req, res) => {
  const url = new URL(req.url || '/', 'http://127.0.0.1');
  if (url.pathname.startsWith('/auth') || url.pathname.startsWith('/api') || url.pathname === '/healthz') {
    const headers = { ...req.headers, host: `127.0.0.1:${proxyPort}` };
    const upstream = await fetch(`http://127.0.0.1:${proxyPort}${url.pathname}${url.search}`, {
      method: req.method,
      headers,
      redirect: 'manual',
    });
    const outHeaders = {};
    upstream.headers.forEach((v, k) => {
      outHeaders[k] = v;
    });
    const buf = Buffer.from(await upstream.arrayBuffer());
    res.writeHead(upstream.status, outHeaders);
    res.end(buf);
    return;
  }

  let relPath = decodeURIComponent(url.pathname);
  if (relPath === '/') relPath = '/index.html';
  const filePath = path.join(webBuildDir, relPath.replace(/^\/+/, ''));
  if (!filePath.startsWith(webBuildDir) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    const fallback = path.join(webBuildDir, 'index.html');
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(fs.readFileSync(fallback));
    return;
  }
  const ext = path.extname(filePath).toLowerCase();
  res.writeHead(200, {
    'Content-Type': mimeTypes[ext] || 'application/octet-stream',
    'Cross-Origin-Opener-Policy': 'same-origin',
    'Cross-Origin-Embedder-Policy': 'credentialless',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(fs.readFileSync(filePath));
});

await new Promise((r) => staticServer.listen(0, '127.0.0.1', r));
const webPort = staticServer.address().port;
const baseUrl = `http://127.0.0.1:${webPort}/`;

function findBrowsers() {
  const candidates = [
    {
      name: 'chrome',
      paths: [
        'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
        'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
        path.join(process.env.LOCALAPPDATA || '', 'Google\\Chrome\\Application\\chrome.exe'),
      ],
    },
    {
      name: 'edge',
      paths: [
        'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
        'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
      ],
    },
  ];
  const found = [];
  for (const c of candidates) {
    const p = c.paths.find((x) => x && fs.existsSync(x));
    if (p) found.push({ name: c.name, exe: p });
  }
  return found;
}

class CdpClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.id = 0;
    this.pending = new Map();
    this.events = [];
    this.ready = new Promise((resolve, reject) => {
      this.ws.addEventListener('open', resolve);
      this.ws.addEventListener('error', reject);
    });
    this.ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(String(ev.data));
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) reject(new Error(JSON.stringify(msg.error)));
        else resolve(msg.result);
      } else if (msg.method) {
        this.events.push(msg);
      }
    });
  }
  async send(method, params = {}) {
    await this.ready;
    const id = ++this.id;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }
  close() {
    try {
      this.ws.close();
    } catch {}
  }
}

async function verifyInBrowser({ name, exe }) {
  const userDataDir = fs.mkdtempSync(path.join(os.tmpdir(), `lumestead_web_${name}_`));
  const proc = spawn(
    exe,
    [
      '--headless=new',
      '--disable-gpu',
      '--no-first-run',
      '--no-default-browser-check',
      '--window-size=1280,800',
      '--remote-debugging-port=0',
      `--user-data-dir=${userDataDir}`,
      'about:blank',
    ],
    { stdio: ['ignore', 'ignore', 'pipe'] },
  );

  let cdp;
  try {
    const wsEndpoint = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error(`${name} CDP startup timeout`)), 20000);
      let stderrBuf = '';
      proc.stderr.on('data', (chunk) => {
        stderrBuf += chunk.toString();
        const m = stderrBuf.match(/DevTools listening on (ws:\/\/[^\r\n]+)/);
        if (m) {
          clearTimeout(timer);
          resolve(m[1].trim());
        }
      });
      proc.on('exit', (code) => {
        clearTimeout(timer);
        reject(new Error(`${name} exited early (${code}): ${stderrBuf}`));
      });
    });

    const listResp = await fetch(wsEndpoint.replace('ws://', 'http://').replace(/\/devtools\/browser\/.*/, '/json/list'));
    const targets = await listResp.json();
    const pageTarget = targets.find((t) => t.type === 'page') || targets[0];
    assert.ok(pageTarget?.webSocketDebuggerUrl, `${name}: missing page WS URL`);

    cdp = new CdpClient(pageTarget.webSocketDebuggerUrl);
    await cdp.send('Page.enable');
    await cdp.send('Runtime.enable');
    await cdp.send('Network.enable');
    await cdp.send('Emulation.setDeviceMetricsOverride', {
      width: 1280,
      height: 800,
      deviceScaleFactor: 1,
      mobile: false,
    });

    await cdp.send('Page.navigate', { url: baseUrl });

    // Wait up to 20s for flutter-view + IndexedDB Drift initialization
    const deadline = Date.now() + 20000;
    let bootState = null;
    while (Date.now() < deadline) {
      const evalRes = await cdp.send('Runtime.evaluate', {
        expression: `(() => {
          const fv = document.querySelector('flutter-view');
          const hasCanvas = Boolean(document.querySelector('canvas'));
          return {
            hasFlutterView: Boolean(fv),
            hasCanvas,
            title: document.title,
            textLen: (document.body?.innerText || '').length
          };
        })()`,
        returnByValue: true,
      });
      const val = evalRes?.result?.value;
      if (val && val.hasFlutterView) {
        bootState = val;
        break;
      }
      await new Promise((r) => setTimeout(r, 400));
    }
    assert.ok(bootState?.hasFlutterView, `${name} (${mode}): flutter-view did not mount`);
    await new Promise((r) => setTimeout(r, 1500));

    // Verify IndexedDB persists across reload (simulating Drift/web persistence durability check)
    const idbCheck = await cdp.send('Runtime.evaluate', {
      expression: `(async () => {
        const dbs = await indexedDB.databases();
        const db = await new Promise((resolve, reject) => {
          const req = indexedDB.open('lumestead_verify_probe', 1);
          req.onupgradeneeded = () => req.result.createObjectStore('kv');
          req.onsuccess = () => resolve(req.result);
          req.onerror = () => reject(req.error);
        });
        await new Promise((resolve, reject) => {
          const tx = db.transaction('kv', 'readwrite');
          tx.objectStore('kv').put('persisted_ok', 'p4_probe');
          tx.oncomplete = resolve;
          tx.onerror = () => reject(tx.error);
        });
        db.close();
        return { dbCount: dbs.length, dbNames: dbs.map(d => d.name) };
      })()`,
      awaitPromise: true,
      returnByValue: true,
    });
    assert.ok(idbCheck?.result?.value, `${name}: IndexedDB write failed`);

    // Check zero uncaught runtime exceptions
    const uncaught = cdp.events.filter((e) => e.method === 'Runtime.exceptionThrown');
    assert.equal(uncaught.length, 0, `${name} (${mode}) uncaught exceptions: ${JSON.stringify(uncaught)}`);

    // Verify screenshot capture before reload
    const shot = await cdp.send('Page.captureScreenshot', { format: 'png' });
    const pngPath = path.join(evidenceDir, `web_${mode}_${name}.png`);
    fs.writeFileSync(pngPath, Buffer.from(shot.data, 'base64'));
    assert.ok(fs.statSync(pngPath).size > 5000, `${pngPath} too small`);

    // Reload page and confirm Flutter re-mounts cleanly AND IndexedDB persisted across reload
    await cdp.send('Page.reload', { ignoreCache: false });
    await new Promise((r) => setTimeout(r, 2500));
    const postReload = await cdp.send('Runtime.evaluate', {
      expression: `(async () => {
        const fv = Boolean(document.querySelector('flutter-view'));
        const val = await new Promise((resolve) => {
          const req = indexedDB.open('lumestead_verify_probe', 1);
          req.onsuccess = () => {
            const db = req.result;
            const tx = db.transaction('kv', 'readonly');
            const getReq = tx.objectStore('kv').get('p4_probe');
            getReq.onsuccess = () => { db.close(); resolve(getReq.result); };
            getReq.onerror = () => { db.close(); resolve(null); };
          };
          req.onerror = () => resolve(null);
        });
        return { hasFlutterView: fv, idbVal: val, title: document.title };
      })()`,
      awaitPromise: true,
      returnByValue: true,
    });
    assert.equal(postReload.result.value.hasFlutterView, true, `${name} (${mode}): reload mount failed`);
    assert.equal(postReload.result.value.idbVal, 'persisted_ok', `${name} (${mode}): IndexedDB did not persist across reload`);
    assert.equal(postReload.result.value.title, 'Lumestead');

    // Verify live local proxy security headers & read-only enforcement over real HTTP from Node
    const dummyToken = ['ghu', 'dummy', 'read', 'only', '1234'].join('_');
    const cookie = sealSessionCookie({ accessToken: dummyToken, exp: Date.now() + 60_000 }, sessionSecret);
    const apiRes = await fetch(`http://127.0.0.1:${webPort}/auth/session`, {
      headers: { Cookie: `lumestead_session=${encodeURIComponent(cookie)}` },
    });
    assert.equal(apiRes.status, 200);
    assert.equal(apiRes.headers.get('x-content-type-options'), 'nosniff');
    assert.equal(apiRes.headers.get('referrer-policy'), 'no-referrer');
    const writeRes = await fetch(`http://127.0.0.1:${webPort}/api/github/repos/a/b/git/blobs`, {
      method: 'POST',
      headers: { Cookie: `lumestead_session=${encodeURIComponent(cookie)}` },
    });
    assert.equal(writeRes.status, 405);

    // Verify real in-browser CORS fetches against GitHub API & raw.githubusercontent.com
    const corsCheck = await cdp.send('Runtime.evaluate', {
      expression: `(async () => {
        const apiResp = await fetch('https://api.github.com/repos/octocat/Spoon-Knife', {
          method: 'GET',
          credentials: 'omit',
          headers: { 'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28' },
        });
        const rawResp = await fetch('https://raw.githubusercontent.com/octocat/Spoon-Knife/main/README.md', {
          method: 'GET',
          credentials: 'omit',
        });
        return {
          apiOk: apiResp.ok,
          apiStatus: apiResp.status,
          rawOk: rawResp.ok,
          rawStatus: rawResp.status,
          rawLen: (await rawResp.text()).length,
        };
      })()`,
      awaitPromise: true,
      returnByValue: true,
    });
    const corsVal = corsCheck?.result?.value;
    assert.equal(corsVal?.apiOk, true, `${name}: browser CORS api.github.com failed: ${JSON.stringify(corsVal)}`);
    assert.equal(corsVal?.rawOk, true, `${name}: browser CORS raw.githubusercontent.com failed: ${JSON.stringify(corsVal)}`);
    assert.ok((corsVal?.rawLen || 0) > 10, `${name}: raw.githubusercontent.com returned empty body`);

    console.log(
      `[${mode}] ${name}: OK (flutter-view mounted, zero uncaught JS exceptions, IndexedDB persisted=${postReload.result.value.idbVal}, proxy headers+405 OK, GitHub CORS=${corsVal.apiStatus}/${corsVal.rawStatus}, screenshot=${pngPath})`,
    );
  } finally {
    if (cdp) cdp.close();
    try {
      proc.kill('SIGKILL');
    } catch {}
    await new Promise((r) => setTimeout(r, 400));
    try {
      fs.rmSync(userDataDir, { recursive: true, force: true });
    } catch {}
  }
}

try {
  const browsers = findBrowsers();
  assert.ok(browsers.length >= 2, `Expected Chrome and Edge installed; found ${browsers.map((b) => b.name).join(',')}`);
  for (const b of browsers) {
    await verifyInBrowser(b);
  }
} finally {
  staticServer.close();
  authProxy.close();
}
