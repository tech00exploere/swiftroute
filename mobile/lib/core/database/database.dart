import 'package:drift/drift.dart';
import 'package:swiftroute/core/database/connection/connection.dart';

part 'database.g.dart';

class CachedOrders extends Table {
  TextColumn get id => text()();
  TextColumn get status => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class SyncOutbox extends Table {
  TextColumn get eventId => text()(); // UUIDv4
  TextColumn get deliveryId => text()();
  TextColumn get eventType => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get localCreatedAt => dateTime()();
  IntColumn get sequenceNumber => integer().withDefault(const Constant(0))();
  TextColumn get syncStatus => text().withDefault(const Constant('PENDING'))(); // PENDING, SYNCING, ACKNOWLEDGED, RETRY_PENDING
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextRetryAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get acknowledgedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {eventId};
}

@DriftDatabase(tables: [CachedOrders, SyncOutbox])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? e]) : super(e ?? openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (migrator, from, to) async {
          if (from < 2) {
            await migrator.createTable(syncOutbox);
          }
        },
      );

  Future<void> queueEvent({
    required String eventId,
    required String deliveryId,
    required String eventType,
    required String payloadJson,
    required int sequenceNumber,
  }) async {
    await into(syncOutbox).insert(
      SyncOutboxCompanion.insert(
        eventId: eventId,
        deliveryId: deliveryId,
        eventType: eventType,
        payloadJson: payloadJson,
        localCreatedAt: DateTime.now(),
        sequenceNumber: Value(sequenceNumber),
        syncStatus: const Value('PENDING'),
        retryCount: const Value(0),
      ),
      mode: InsertMode.insertOrReplace,
    );
  }

  Future<List<SyncOutboxData>> getPendingEvents() {
    return (select(syncOutbox)
          ..where((t) => t.syncStatus.isIn(['PENDING', 'RETRY_PENDING']))
          ..orderBy([(t) => OrderingTerm.asc(t.sequenceNumber)]))
        .get();
  }

  Future<void> updateEventStatus(String eventId, String status, {String? error}) async {
    final updateCompanion = SyncOutboxCompanion(
      syncStatus: Value(status),
      lastError: Value(error),
      retryCount: status == 'RETRY_PENDING' ? const Value(1) : const Value(0),
      acknowledgedAt: status == 'ACKNOWLEDGED' ? Value(DateTime.now()) : const Value(null),
    );
    await (update(syncOutbox)..where((t) => t.eventId.equals(eventId))).write(updateCompanion);
  }

  Future<void> removeEvent(String eventId) async {
    await (delete(syncOutbox)..where((t) => t.eventId.equals(eventId))).go();
  }

  /// Clears all locally persisted orders and sync outbox rows on logout or account switch.
  Future<void> clearAllLocalData() async {
    await delete(cachedOrders).go();
    await delete(syncOutbox).go();
  }
}
