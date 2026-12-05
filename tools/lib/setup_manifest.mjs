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

export const VALID_SETUP_MODES = ['readonly', 'management', 'production'];

export function resolveSetupMode(args) {
  let raw = '';
  const idx = args.indexOf('--mode');
  if (idx !== -1 && args[idx + 1]) {
    raw = args[idx + 1].trim().toLowerCase();
  } else {
    const eq = args.find((a) => a.startsWith('--mode='));
    if (eq) raw = eq.slice('--mode='.length).trim().toLowerCase();
  }
  if (raw === 'management') return 'management';
  if (raw === 'production' || raw === 'prod') return 'production';
  return 'readonly';
}

export function resolveProductionOrigin({ args = [], env = process.env, rootDir } = {}) {
  const domainArg = args.find((a) => a.startsWith('--domain='))?.slice('--domain='.length)?.trim();
  const originArg = args.find((a) => a.startsWith('--origin='))?.slice('--origin='.length)?.trim();
  const fileEnv = rootDir ? parseEnvFile(path.join(rootDir, '.env.local')) : {};
  const candidate =
    originArg ||
    domainArg ||
    env.LUMESTEAD_PRODUCTION_ORIGIN ||
    env.LUMESTEAD_PRODUCTION_DOMAIN ||
    env.ALLOWED_WEB_ORIGIN ||
    fileEnv.LUMESTEAD_PRODUCTION_ORIGIN ||
    fileEnv.LUMESTEAD_PRODUCTION_DOMAIN ||
    fileEnv.ALLOWED_WEB_ORIGIN ||
    '';
  const clean = candidate.trim().replace(/\/+$/, '');
  if (!clean) return '';
  if (/^https?:\/\//i.test(clean)) return clean;
  return `https://${clean}`;
}

function isValidHttpUrl(value) {
  if (typeof value !== 'string' || !value.trim()) return false;
  try {
    const parsed = new URL(value);
    return parsed.protocol === 'http:' || parsed.protocol === 'https:';
  } catch {
    return false;
  }
}

export function validateAppManifest(manifest) {
  const errors = [];
  if (!manifest || typeof manifest !== 'object' || Array.isArray(manifest)) {
    return { valid: false, errors: ['manifest must be a JSON object'] };
  }
  if (typeof manifest.name !== 'string' || !manifest.name.trim()) {
    errors.push('name: non-empty string is required');
  }
  if (!isValidHttpUrl(manifest.url)) {
    errors.push('url: valid http(s) homepage URL is required');
  }
  if (!isValidHttpUrl(manifest.redirect_url)) {
    errors.push('redirect_url: valid http(s) manifest redirect_url is required');
  }
  if (!Array.isArray(manifest.callback_urls) || manifest.callback_urls.length === 0) {
    errors.push('callback_urls: non-empty array with at least 1 OAuth callback URL is required');
  } else {
    if (manifest.callback_urls.length > 10) {
      errors.push('callback_urls: maximum 10 callback URLs allowed by GitHub');
    }
    for (const u of manifest.callback_urls) {
      if (!isValidHttpUrl(u)) {
        errors.push(`callback_urls: invalid URL "${u}"`);
      }
    }
  }
  if (typeof manifest.public !== 'boolean') {
    errors.push('public: boolean is required');
  }
  if (
    !manifest.default_permissions ||
    typeof manifest.default_permissions !== 'object' ||
    Array.isArray(manifest.default_permissions)
  ) {
    errors.push('default_permissions: object is required');
  } else {
    if (manifest.default_permissions.metadata !== 'read') {
      errors.push('default_permissions.metadata: must be "read"');
    }
    if (!['read', 'write'].includes(manifest.default_permissions.contents)) {
      errors.push('default_permissions.contents: must be "read" or "write"');
    }
  }
  if (!Array.isArray(manifest.default_events)) {
    errors.push('default_events: array is required');
  }
  if (manifest.hook_attributes !== undefined) {
    if (
      !manifest.hook_attributes ||
      typeof manifest.hook_attributes !== 'object' ||
      !isValidHttpUrl(manifest.hook_attributes.url) ||
      typeof manifest.hook_attributes.active !== 'boolean'
    ) {
      errors.push('hook_attributes: must specify { url: public http(s) URL, active: boolean }');
    } else if (/^https?:\/\/(localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])(?::|\/|$)/i.test(manifest.hook_attributes.url)) {
      errors.push('hook_attributes.url: GitHub rejects localhost/loopback webhook URLs; omit hook_attributes or use a public URL');
    }
  }
  if (typeof manifest.request_oauth_on_install !== 'boolean') {
    errors.push('request_oauth_on_install: boolean is required');
  }
  return { valid: errors.length === 0, errors };
}

export function buildAppManifest({
  chosenName,
  mode,
  port,
  webAuthPort = 8787,
  productionOrigin = '',
}) {
  const isManagement = mode === 'management';
  const isProduction = mode === 'production';

  let callbackUrls;
  let homepageUrl = 'https://github.com/lumestead';

  if (isProduction) {
    const cleanOrigin = String(productionOrigin || '').trim().replace(/\/+$/, '');
    if (!isValidHttpUrl(cleanOrigin) || /localhost|127\.0\.0\.1/i.test(cleanOrigin)) {
      throw new Error(
        'Production manifest requires a public web domain/origin (pass --domain=<your-domain> or set LUMESTEAD_PRODUCTION_DOMAIN / ALLOWED_WEB_ORIGIN to an https:// URL).',
      );
    }
    homepageUrl = cleanOrigin;
    callbackUrls = [`${cleanOrigin}/auth/callback`];
  } else if (isManagement) {
    // Native Management app uses Device Flow + local loopback callback placeholder required by GitHub Manifests.
    callbackUrls = [`http://localhost:${port}/oauth/callback`];
  } else {
    callbackUrls = [`http://localhost:${webAuthPort}/auth/callback`];
  }

  // Omit optional hook_attributes since Lumestead subscribes to 0 webhooks (default_events: [])
  // and GitHub rejects unreachable localhost webhook URLs in manifests.
  const manifest = {
    name: chosenName,
    url: homepageUrl,
    redirect_url: `http://127.0.0.1:${port}/callback`,
    callback_urls: callbackUrls,
    public: isProduction,
    default_permissions: {
      metadata: 'read',
      contents: isManagement ? 'write' : 'read',
    },
    default_events: [],
    request_oauth_on_install: true,
  };

  const validation = validateAppManifest(manifest);
  if (!validation.valid) {
    throw new Error(`Invalid GitHub App manifest:\n- ${validation.errors.join('\n- ')}`);
  }
  return manifest;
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
    ...(existingFlutter.LUMESTEAD_MANAGEMENT_CLIENT_ID
      ? { LUMESTEAD_MANAGEMENT_CLIENT_ID: existingFlutter.LUMESTEAD_MANAGEMENT_CLIENT_ID }
      : {}),
    ...(existingFlutter.LUMESTEAD_MANAGEMENT_APP_SLUG
      ? { LUMESTEAD_MANAGEMENT_APP_SLUG: existingFlutter.LUMESTEAD_MANAGEMENT_APP_SLUG }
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

  // Official release builds (--dart-define-from-file=env/flutter.official.json) also carry public client IDs/slugs (never secrets).
  const officialJsonPath = path.join(envDir, 'flutter.official.json');
  if (isManagement || mode === 'production' || fs.existsSync(officialJsonPath)) {
    const existingOfficial = fs.existsSync(officialJsonPath)
      ? JSON.parse(fs.readFileSync(officialJsonPath, 'utf8'))
      : {};
    const nextOfficial = {
      LUMESTEAD_APP_NAME: existingOfficial.LUMESTEAD_APP_NAME || 'Lumestead',
      LUMESTEAD_BUNDLE_ID: existingOfficial.LUMESTEAD_BUNDLE_ID || 'app.lumestead.client',
      ...(existingOfficial.LUMESTEAD_GITHUB_CLIENT_ID
        ? { LUMESTEAD_GITHUB_CLIENT_ID: existingOfficial.LUMESTEAD_GITHUB_CLIENT_ID }
        : {}),
      ...(existingOfficial.LUMESTEAD_GITHUB_APP_SLUG
        ? { LUMESTEAD_GITHUB_APP_SLUG: existingOfficial.LUMESTEAD_GITHUB_APP_SLUG }
        : {}),
      ...(existingOfficial.LUMESTEAD_MANAGEMENT_CLIENT_ID
        ? { LUMESTEAD_MANAGEMENT_CLIENT_ID: existingOfficial.LUMESTEAD_MANAGEMENT_CLIENT_ID }
        : {}),
      ...(existingOfficial.LUMESTEAD_MANAGEMENT_APP_SLUG
        ? { LUMESTEAD_MANAGEMENT_APP_SLUG: existingOfficial.LUMESTEAD_MANAGEMENT_APP_SLUG }
        : {}),
      ...(isManagement
        ? {
            LUMESTEAD_MANAGEMENT_CLIENT_ID: data.client_id,
            LUMESTEAD_MANAGEMENT_APP_SLUG: data.slug,
          }
        : mode === 'production'
          ? {
              LUMESTEAD_GITHUB_CLIENT_ID: data.client_id,
              LUMESTEAD_GITHUB_APP_SLUG: data.slug,
            }
          : {}),
    };
    fs.writeFileSync(officialJsonPath, JSON.stringify(nextOfficial, null, 2) + '\n', 'utf8');
  }

  return { pemRel, flutterJsonPath, officialJsonPath };
}
