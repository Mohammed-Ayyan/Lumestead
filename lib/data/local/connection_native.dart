import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

QueryExecutor connectLumesteadDatabase() {
  return driftDatabase(name: 'lumestead_index');
}
