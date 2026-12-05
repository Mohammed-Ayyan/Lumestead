import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

/// Opens the native Drift SQLite metadata index inside Application Support
/// (`%APPDATA%` on Windows), keeping the database strictly outside OneDrive or
/// cloud-synced user document folders.
QueryExecutor connectLumesteadDatabase() {
  return driftDatabase(
    name: 'lumestead_index',
    native: const DriftNativeOptions(
      databaseDirectory: getApplicationSupportDirectory,
    ),
  );
}
