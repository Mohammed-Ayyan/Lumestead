import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

export function parseEnvFile(filePath) {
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

export function writeEnvMap(filePath, entries) {
  const lines = Object.entries(entries).map(([k, v]) => `${k}=${v ?? ''}`);
  fs.writeFileSync(filePath, lines.join('\n') + '\n', { encoding: 'utf8', mode: 0o600 });
}

export function resolveSetupMode(args) {
  const idx = args.indexOf('--mode');
  if (idx !== -1 && args[idx + 1]) {
    const v = args[idx + 1].trim().toLowerCase();
    return v === 'management' ? 'management' : 'readonly';
  }
  const eq = args.find((a) => a.startsWith('--mode='));
  if (eq) {
    const v = eq.slice('--mode='.length).trim().toLowerCase();
    return v === 'management' ? 'management' : 'readonly';
  }
  return 'readonly';
}

export function buildAppManifest({ chosenName, mode, port, webAuthPort }) {
  const isManagement = mode === 'management';
  return {
    name: chosenName,
    url: 'https://github.com/lumestead',
    redirect_url: `http://127.0.0.1:${port}/callback`,
    // Management app is strictly native Device Flow; only Read-Only serves hosted web OAuth callbacks.
    ...(isManagement ? {} : { callback_urls: [`http://localhost:${webAuthPort}/auth/callback`] }),
    public: false,
    default_permissions: {
      metadata: 'read',
      contents: isManagement ? 'write' : 'read',
    },
    default_events: [],
    request_oauth_on_install: true,
  };
}

export function persistConvertedApp({ rootDir, mode, data, webAuthPort, webOrigin }) {
  const envDir = path.join(rootDir, 'env');
  fs.mkdirSync(envDir, { recursive: true });
  const isManagement = mode === 'management';

  const pemRel = isManagement
    ? 'env/lumestead-management.private-key.pem'
    : 'env/lumestead-readonly.private-key.pem';
  const pemAbs = path.join(rootDir, pemRel);
  fs.writeFileSync(pemAbs, String(data.pem || ''), { encoding: 'utf8', mode: 0o600 });

  const existingLocal = parseEnvFile(path.join(rootDir, '.env.local'));
  const sessionSecret = existingLocal.SESSION_COOKIE_SECRET || crypto.randomBytes(32).toString('hex');

  const envLocal = {
    ...existingLocal,
    LUMESTEAD_APP_NAME: existingLocal.LUMESTEAD_APP_NAME || 'Lumestead',
    LUMESTEAD_BUNDLE_ID: existingLocal.LUMESTEAD_BUNDLE_ID || 'app.lumestead.client',
    ...(isManagement
      ? {
          LUMESTEAD_MANAGEMENT_CLIENT_ID: data.client_id,
          LUMESTEAD_MANAGEMENT_APP_SLUG: data.slug,
          MANAGEMENT_GITHUB_APP_ID: String(data.id),
          MANAGEMENT_GITHUB_CLIENT_ID: data.client_id,
          MANAGEMENT_GITHUB_CLIENT_SECRET: data.client_secret,
          MANAGEMENT_GITHUB_WEBHOOK_SECRET: data.webhook_secret || '',
          MANAGEMENT_GITHUB_APP_PRIVATE_KEY_PATH: pemRel,
        }
      : {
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
        }),
  };
  writeEnvMap(path.join(rootDir, '.env.local'), envLocal);

  if (!isManagement) {
    // Hosted web proxy holds ONLY read-only credentials (zero management keys).
    writeEnvMap(path.join(envDir, 'web_auth.local.env'), {
      PORT: String(webAuthPort),
      GITHUB_APP_ID: String(data.id),
      GITHUB_CLIENT_ID: data.client_id,
      GITHUB_CLIENT_SECRET: data.client_secret,
      SESSION_COOKIE_SECRET: sessionSecret,
      ALLOWED_WEB_ORIGIN: webOrigin,
      PREVIEW_MAX_ITEMS: '250',
      PREVIEW_MAX_THUMB_BYTES: '5242880',
    });
  }

  const flutterJsonPath = path.join(envDir, 'flutter.local.json');
  const existingFlutter = fs.existsSync(flutterJsonPath)
    ? JSON.parse(fs.readFileSync(flutterJsonPath, 'utf8'))
    : {};
  const nextFlutter = {
    LUMESTEAD_APP_NAME: existingFlutter.LUMESTEAD_APP_NAME || 'Lumestead',
    LUMESTEAD_BUNDLE_ID: existingFlutter.LUMESTEAD_BUNDLE_ID || 'app.lumestead.client',
    ...(existingFlutter.LUMESTEAD_GITHUB_CLIENT_ID
      ? { LUMESTEAD_GITHUB_CLIENT_ID: existingFlutter.LUMESTEAD_GITHUB_CLIENT_ID }
      : {}),
    ...(existingFlutter.LUMESTEAD_GITHUB_APP_SLUG
      ? { LUMESTEAD_GITHUB_APP_SLUG: existingFlutter.LUMESTEAD_GITHUB_APP_SLUG }
      : {}),
    ...(existingFlutter.LUMESTEAD_GITHUB_AUTH_BROKER_URL
      ? { LUMESTEAD_GITHUB_AUTH_BROKER_URL: existingFlutter.LUMESTEAD_GITHUB_AUTH_BROKER_URL }
      : {}),
    ...(isManagement
      ? {
          LUMESTEAD_MANAGEMENT_CLIENT_ID: data.client_id,
          LUMESTEAD_MANAGEMENT_APP_SLUG: data.slug,
        }
      : {
          LUMESTEAD_GITHUB_CLIENT_ID: data.client_id,
          LUMESTEAD_GITHUB_APP_SLUG: data.slug,
          LUMESTEAD_GITHUB_AUTH_BROKER_URL: `http://localhost:${webAuthPort}`,
        }),
  };
  fs.writeFileSync(flutterJsonPath, JSON.stringify(nextFlutter, null, 2) + '\n', 'utf8');

  return { pemRel, flutterJsonPath };
}
