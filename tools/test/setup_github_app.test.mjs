import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import {
  buildAppManifest,
  parseEnvFile,
  persistConvertedApp,
  resolveProductionOrigin,
  resolveSetupMode,
  validateAppManifest,
} from '../lib/setup_manifest.mjs';

test('resolveSetupMode parses readonly, management, and production flags', () => {
  assert.equal(resolveSetupMode([]), 'readonly');
  assert.equal(resolveSetupMode(['--mode', 'management']), 'management');
  assert.equal(resolveSetupMode(['--mode=management']), 'management');
  assert.equal(resolveSetupMode(['--mode=readonly']), 'readonly');
  assert.equal(resolveSetupMode(['--mode', 'production']), 'production');
  assert.equal(resolveSetupMode(['--mode=prod']), 'production');
});

test('readonly manifest includes non-empty callback_urls and Contents read permission', () => {
  const ro = buildAppManifest({ chosenName: 'Lumestead Read', mode: 'readonly', port: 9999, webAuthPort: 8787 });
  assert.equal(validateAppManifest(ro).valid, true);
  assert.equal(Array.isArray(ro.callback_urls) && ro.callback_urls.length > 0, true);
  assert.equal(ro.callback_urls[0], 'http://localhost:8787/auth/callback');
  assert.deepEqual(ro.default_permissions, { metadata: 'read', contents: 'read' });
  assert.equal(ro.public, false);
});

test('management manifest includes localhost callback_urls placeholder and Contents write permission', () => {
  const mgmt = buildAppManifest({ chosenName: 'Lumestead Mgmt', mode: 'management', port: 9999, webAuthPort: 8787 });
  assert.equal(validateAppManifest(mgmt).valid, true);
  assert.equal(Array.isArray(mgmt.callback_urls) && mgmt.callback_urls.length > 0, true);
  assert.equal(mgmt.callback_urls[0], 'http://localhost:9999/oauth/callback');
  assert.deepEqual(mgmt.default_permissions, { metadata: 'read', contents: 'write' });
  assert.equal(mgmt.public, false);
});

test('production manifest uses configured https domain callback_urls, public=true, and Contents read', () => {
  const origin = resolveProductionOrigin({ args: ['--domain=preview.lumestead.example'] });
  const prod = buildAppManifest({
    chosenName: 'Lumestead',
    mode: 'production',
    port: 9999,
    productionOrigin: origin,
  });
  assert.equal(validateAppManifest(prod).valid, true);
  assert.equal(Array.isArray(prod.callback_urls) && prod.callback_urls.length > 0, true);
  assert.equal(prod.callback_urls[0], 'https://preview.lumestead.example/auth/callback');
  assert.deepEqual(prod.default_permissions, { metadata: 'read', contents: 'read' });
  assert.equal(prod.public, true);
  assert.throws(
    () => buildAppManifest({ chosenName: 'Lumestead', mode: 'production', port: 9999, productionOrigin: '' }),
    /Production manifest requires/,
  );
});

test('validateAppManifest flags missing parameters and rejects localhost hook_attributes URLs', () => {
  const invalid = validateAppManifest({ name: '' });
  assert.equal(invalid.valid, false);
  assert.ok(invalid.errors.some((e) => e.includes('callback_urls')));
  assert.ok(invalid.errors.some((e) => e.includes('redirect_url')));
  assert.ok(invalid.errors.some((e) => e.includes('url')));
  assert.ok(invalid.errors.some((e) => e.includes('default_permissions')));

  const badHook = validateAppManifest({
    name: 'Lumestead Test',
    url: 'https://github.com/lumestead',
    redirect_url: 'http://127.0.0.1:9999/callback',
    callback_urls: ['http://localhost:9999/oauth/callback'],
    hook_attributes: { url: 'http://localhost:9999/webhook', active: false },
    public: false,
    default_permissions: { metadata: 'read', contents: 'write' },
    default_events: [],
    request_oauth_on_install: true,
  });
  assert.equal(badHook.valid, false);
  assert.ok(badHook.errors.some((e) => e.includes('hook_attributes.url')));

  for (const mode of ['readonly', 'management', 'production']) {
    const m = buildAppManifest({
      chosenName: `Lumestead ${mode}`,
      mode,
      port: 9999,
      webAuthPort: 8787,
      productionOrigin: 'https://preview.lumestead.example',
    });
    assert.equal(m.hook_attributes, undefined);
  }
});

test('persistConvertedApp keeps web_auth free of management secrets and stores separate PEM/client ID', () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'lumestead-setup-'));
  try {
    persistConvertedApp({
      rootDir: tmp,
      mode: 'readonly',
      webAuthPort: 8787,
      webOrigin: 'http://localhost:8080',
      data: {
        id: 10,
        slug: 'lumestead-ro',
        client_id: 'Iv23liReadOnlyClient',
        client_secret: 'ro_secret_value',
        webhook_secret: 'wh_ro',
        pem: ['---', '--BEGIN RSA PRIVATE KEY-----\nRO\n-----END RSA PRIVATE KEY-----'].join(''),
      },
    });
    persistConvertedApp({
      rootDir: tmp,
      mode: 'management',
      webAuthPort: 8787,
      webOrigin: 'http://localhost:8080',
      data: {
        id: 20,
        slug: 'lumestead-mgmt',
        client_id: 'Iv23liManagementClient',
        client_secret: 'mgmt_secret_value',
        webhook_secret: 'wh_mgmt',
        pem: ['---', '--BEGIN RSA PRIVATE KEY-----\nMGMT\n-----END RSA PRIVATE KEY-----'].join(''),
      },
    });

    const webAuthEnv = fs.readFileSync(path.join(tmp, 'env', 'web_auth.local.env'), 'utf8');
    assert.equal(webAuthEnv.includes('Iv23liManagementClient'), false);
    assert.equal(webAuthEnv.includes('mgmt_secret_value'), false);

    const flutterJson = JSON.parse(fs.readFileSync(path.join(tmp, 'env', 'flutter.local.json'), 'utf8'));
    assert.equal(flutterJson.LUMESTEAD_GITHUB_CLIENT_ID, 'Iv23liReadOnlyClient');
    assert.equal(flutterJson.LUMESTEAD_MANAGEMENT_CLIENT_ID, 'Iv23liManagementClient');
    assert.equal(flutterJson.LUMESTEAD_MANAGEMENT_APP_SLUG, 'lumestead-mgmt');
    assert.equal(JSON.stringify(flutterJson).includes('secret'), false);

    const officialJson = JSON.parse(fs.readFileSync(path.join(tmp, 'env', 'flutter.official.json'), 'utf8'));
    assert.equal(officialJson.LUMESTEAD_MANAGEMENT_CLIENT_ID, 'Iv23liManagementClient');
    assert.equal(officialJson.LUMESTEAD_MANAGEMENT_APP_SLUG, 'lumestead-mgmt');
    assert.equal(JSON.stringify(officialJson).includes('secret'), false);

    const envLocal = parseEnvFile(path.join(tmp, '.env.local'));
    assert.equal(envLocal.LUMESTEAD_MANAGEMENT_APP_SLUG, 'lumestead-mgmt');
    assert.equal(fs.existsSync(path.join(tmp, 'env', 'lumestead-management.private-key.pem')), true);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});
