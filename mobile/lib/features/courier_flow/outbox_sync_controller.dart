import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/core/database/database.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:uuid/uuid.dart';

final databaseProvider = Provider<AppDatabase>((ref) => AppDatabase());
final dioClientProvider = Provider<DioClient>((ref) => DioClient());

final outboxSyncControllerProvider = StateNotifierProvider<OutboxSyncController, AsyncValue<void>>((ref) {
  final db = ref.watch(databaseProvider);
  final dioClient = ref.watch(dioClientProvider);
  return OutboxSyncController(db, dioClient);
});

class OutboxSyncController extends StateNotifier<AsyncValue<void>> {
  final AppDatabase _db;
  final DioClient _dioClient;
  final Uuid _uuid = const Uuid();

  OutboxSyncController(this._db, this._dioClient) : super(const AsyncValue.data(null));

  Future<List<SyncOutboxData>> get pendingMutations async => await _db.getPendingEvents();

  Future<void> forceQueueOffline(String endpoint, Map<String, dynamic> payload) async {
    final eventId = _uuid.v4();
    final payloadJson = jsonEncode(payload);
    final pending = await _db.getPendingEvents();
    final seq = pending.length + 1;

    final deliveryId = payload['delivery_id']?.toString() ?? '';
    if (deliveryId.isEmpty) return;
    final eventType = payload['status']?.toString() ?? 'PICKED_UP';

    await _db.queueEvent(
      eventId: eventId,
      deliveryId: deliveryId,
      eventType: eventType,
      payloadJson: payloadJson,
      sequenceNumber: seq,
    );
    state = const AsyncValue.data(null);
  }

  Future<void> performMutationOfflineFirst(String endpoint, Map<String, dynamic> payload) async {
    try {
      await _dioClient.dio.post(endpoint, data: payload);
    } catch (_) {
      await forceQueueOffline(endpoint, payload);
    }
  }

  /// Queue delivery event in durable Drift SQLite outbox
  Future<void> queueDeliveryEvent(String deliveryId, String eventType, Map<String, dynamic> payload) async {
    final eventId = _uuid.v4();
    final payloadJson = jsonEncode(payload);

    // Get current max sequence number for delivery
    final pending = await _db.getPendingEvents();
    final seq = pending.length + 1;

    await _db.queueEvent(
      eventId: eventId,
      deliveryId: deliveryId,
      eventType: eventType,
      payloadJson: payloadJson,
      sequenceNumber: seq,
    );
    // Attempt immediate flush; stays queued in SyncOutbox if offline
    await syncOutboxQueue();
  }

  /// Synchronize pending outbox events sequentially with backend
  Future<void> syncOutboxQueue() async {
    state = const AsyncValue.loading();
    try {
      final pendingEvents = await _db.getPendingEvents();

      for (final event in pendingEvents) {
        await _db.updateEventStatus(event.eventId, 'SYNCING');

        try {
          final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
          payload['event_id'] = event.eventId;
          payload['delivery_id'] = event.deliveryId;
          payload['event_type'] = event.eventType;

          // Send to authenticated backend event processing endpoint
          await _dioClient.dio.post('/deliveries/${event.deliveryId}/events', data: payload);

          // Mark as acknowledged and remove from local outbox queue
          await _db.updateEventStatus(event.eventId, 'ACKNOWLEDGED');
          await _db.removeEvent(event.eventId);
        } catch (e) {
          // Mark as retry pending with exponential backoff / error state
          await _db.updateEventStatus(event.eventId, 'RETRY_PENDING', error: e.toString());
          break; // Stop syncing on network drop
        }
      }
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  String getStatusMessage(String status) {
    switch (status) {
      case 'PENDING':
        return 'Saved on your device. Waiting for connection.';
      case 'SYNCING':
        return 'Syncing your delivery update...';
      case 'ACKNOWLEDGED':
        return 'Delivery update synced successfully.';
      case 'RETRY_PENDING':
        return "We couldn't sync this update. We'll try again.";
      default:
        return 'Pending synchronization';
    }
  }
}
