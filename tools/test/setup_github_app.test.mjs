import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import {
  buildAppManifest,
  parseEnvFile,
  persistConvertedApp,
  resolveSetupMode,
} from '../lib/setup_manifest.mjs';

test('resolveSetupMode parses readonly vs management flags', () => {
  assert.equal(resolveSetupMode([]), 'readonly');
  assert.equal(resolveSetupMode(['--mode', 'management']), 'management');
  assert.equal(resolveSetupMode(['--mode=management']), 'management');
  assert.equal(resolveSetupMode(['--mode=readonly']), 'readonly');
});

test('buildAppManifest grants Contents write only in management mode and excludes web callbacks', () => {
  const ro = buildAppManifest({ chosenName: 'Lumestead Read', mode: 'readonly', port: 9999, webAuthPort: 8787 });
  assert.deepEqual(ro.default_permissions, { metadata: 'read', contents: 'read' });
  assert.equal(ro.callback_urls[0], 'http://localhost:8787/auth/callback');

  const mgmt = buildAppManifest({ chosenName: 'Lumestead Mgmt', mode: 'management', port: 9999, webAuthPort: 8787 });
  assert.deepEqual(mgmt.default_permissions, { metadata: 'read', contents: 'write' });
  assert.equal(mgmt.callback_urls, undefined);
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
    assert.equal(JSON.stringify(flutterJson).includes('secret'), false);

    const envLocal = parseEnvFile(path.join(tmp, '.env.local'));
    assert.equal(envLocal.LUMESTEAD_MANAGEMENT_APP_SLUG, 'lumestead-mgmt');
    assert.equal(fs.existsSync(path.join(tmp, 'env', 'lumestead-management.private-key.pem')), true);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});
