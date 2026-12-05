import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lumestead/platform/secure_storage/flutter_secure_storage_adapter.dart';

const _probeKey = 'lumestead_p4_cred_probe';
final _probeToken = [
  'LUMESTEAD',
  'DUMMY',
  'SECRET',
  'TOKEN',
  'XYZ',
  '987654',
].join('_');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('writes probe credential to Windows Credential Manager', (
    tester,
  ) async {
    final storage = FlutterSecureStorageAdapter();
    await storage.write(key: _probeKey, value: _probeToken);
    final readBack = await storage.read(key: _probeKey);
    expect(readBack, _probeToken);
  });
}
