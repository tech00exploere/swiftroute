import 'package:drift/drift.dart';
import 'package:drift/web.dart';

QueryExecutor connect() => WebDatabase.withStorage(DriftWebStorage.indexedDb('swiftroute_web'));
