import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';

final dioClientProvider = Provider((ref) => DioClient());

class DeliveryItem {
  final String id;
  final String status; // SEARCHING, ASSIGNED, PICKED_UP, DELIVERED, CANCELLED
  final String pickupAddress;
  final String dropoffAddress;
  final String distance;
  final String dateTime;
  final double fare;
  final String vehicle;
  final String packageCategory;

  DeliveryItem({
    required this.id,
    required this.status,
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.distance,
    required this.dateTime,
    required this.fare,
    required this.vehicle,
    required this.packageCategory,
  });

  bool get isActive => status == 'SEARCHING' || status == 'ASSIGNED' || status == 'PICKED_UP' || status == 'IN_TRANSIT';
}

final deliveriesProvider = StateNotifierProvider<DeliveriesNotifier, DeliveriesState>((ref) {
  final dio = ref.watch(dioClientProvider).dio;
  return DeliveriesNotifier(dio);
});

class DeliveriesState {
  final List<DeliveryItem> orders;
  final int selectedFilterIndex; // 0: All, 1: Active, 2: Completed
  final bool isLoading;
  final String? error;

  DeliveriesState({
    required this.orders,
    required this.selectedFilterIndex,
    required this.isLoading,
    this.error,
  });

  DeliveriesState copyWith({
    List<DeliveryItem>? orders,
    int? selectedFilterIndex,
    bool? isLoading,
    String? error,
  }) {
    return DeliveriesState(
      orders: orders ?? this.orders,
      selectedFilterIndex: selectedFilterIndex ?? this.selectedFilterIndex,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }

  List<DeliveryItem> get filteredOrders {
    if (selectedFilterIndex == 1) {
      return orders.where((o) => o.isActive).toList();
    } else if (selectedFilterIndex == 2) {
      return orders.where((o) => !o.isActive).toList();
    }
    return orders;
  }
}

class DeliveriesNotifier extends StateNotifier<DeliveriesState> {
  final dynamic dio;
  StreamSubscription? _wsSub;

  DeliveriesNotifier(this.dio)
      : super(DeliveriesState(
          orders: [],
          selectedFilterIndex: 0,
          isLoading: false,
        )) {
    fetchOrders();
    _listenWebSocket();
  }

  void _listenWebSocket() {
    final ws = WebSocketManager();
    _wsSub = ws.messages.listen((msg) {
      final type = msg['type'] as String?;
      if (type == 'new_order_offer' ||
          type == 'order_assigned' ||
          type == 'order_accepted' ||
          type == 'pickup_verified' ||
          type == 'delivery_completed' ||
          type == 'delivery_event' ||
          type == 'offer_expired' ||
          type == 'order_status_changed') {
        fetchOrders();
      }
    });
  }

  void setFilter(int index) {
    state = state.copyWith(selectedFilterIndex: index);
  }

  Future<void> fetchOrders() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final response = await dio.get('/orders');
      final List raw = response.data['orders'] ?? [];

      final parsed = raw.map((item) {
        final id = (item['id'] as String?) ?? 'Order';
        final status = (item['status'] as String?) ?? 'SEARCHING';
        final packageType = (item['package_type'] as String?) ?? (item['vehicle_type'] as String? ?? 'Small Parcel');
        final farePaise = (item['fare_paise'] as num?)?.toDouble() ?? 0.0;
        final distKm = (item['distance_km'] as num?)?.toDouble() ?? (((item['route_distance_meters'] as num?)?.toDouble() ?? 0.0) / 1000.0);

        final pAddrRaw = item['pickup_address'] as String?;
        final dAddrRaw = item['dropoff_address'] as String?;

        final pCoords = item['pickup_location']?['coordinates'] as List?;
        final dCoords = item['dropoff_location']?['coordinates'] as List?;

        String pickupAddr = pAddrRaw ?? '';
        if (pickupAddr.isEmpty && pCoords != null && pCoords.length >= 2) {
          pickupAddr = 'Pickup (${pCoords[1].toStringAsFixed(4)}°N, ${pCoords[0].toStringAsFixed(4)}°E)';
        }
        if (pickupAddr.isEmpty) {
          pickupAddr = 'Pickup Location';
        }

        String dropoffAddr = dAddrRaw ?? '';
        if (dropoffAddr.isEmpty && dCoords != null && dCoords.length >= 2) {
          dropoffAddr = 'Drop-Off (${dCoords[1].toStringAsFixed(4)}°N, ${dCoords[0].toStringAsFixed(4)}°E)';
        }
        if (dropoffAddr.isEmpty) {
          dropoffAddr = 'Drop-Off Location';
        }

        final formattedDist = distKm > 0 ? '${distKm.toStringAsFixed(1)} km' : 'Direct Route';

        return DeliveryItem(
          id: id,
          status: status,
          pickupAddress: pickupAddr,
          dropoffAddress: dropoffAddr,
          distance: formattedDist,
          dateTime: 'Recent Order',
          fare: farePaise / 100.0,
          vehicle: packageType,
          packageCategory: packageType,
        );
      }).toList();

      state = state.copyWith(orders: parsed, isLoading: false);
    } catch (e) {
      state = state.copyWith(orders: [], isLoading: false, error: e.toString());
    }
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }
}

class DeliveriesScreen extends ConsumerWidget {
  const DeliveriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deliveriesState = ref.watch(deliveriesProvider);
    final notifier = ref.read(deliveriesProvider.notifier);

    final filteredList = deliveriesState.filteredOrders;

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        decoration: BoxDecoration(
          color: AppTheme.canvasBg,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [AppTheme.cardShadow],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Scaffold(
            backgroundColor: AppTheme.canvasBg,
            appBar: AppBar(
              title: Row(
                children: [
                  const Text('My Deliveries', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.textDark)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.obsidianslate.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${deliveriesState.orders.length}',
                      style: const TextStyle(color: AppTheme.obsidianslate, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: Column(
              children: [
                // Segmented Control Filter Bar
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        _buildFilterPill(context, ref, 'All (${deliveriesState.orders.length})', 0, deliveriesState.selectedFilterIndex),
                        _buildFilterPill(context, ref, 'Active (${deliveriesState.orders.where((o) => o.isActive).length})', 1, deliveriesState.selectedFilterIndex),
                        _buildFilterPill(context, ref, 'Completed (${deliveriesState.orders.where((o) => !o.isActive).length})', 2, deliveriesState.selectedFilterIndex),
                      ],
                    ),
                  ),
                ),

                // Pull-to-refresh Order List
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: notifier.fetchOrders,
                    color: AppTheme.obsidianslate,
                    child: filteredList.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 60),
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24.0),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.inbox_outlined, size: 56, color: AppTheme.textMuted),
                                      const SizedBox(height: 14),
                                      const Text('No Deliveries Found', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textDark)),
                                      const SizedBox(height: 4),
                                      const Text('You have no active or past deliveries yet.', textAlign: TextAlign.center, style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
                                      const SizedBox(height: 20),
                                      ElevatedButton.icon(
                                        onPressed: () => context.go('/customer'),
                                        icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                                        label: const Text('Book Your First Delivery', style: TextStyle(fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppTheme.obsidianslate,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: filteredList.length,
                            itemBuilder: (context, index) {
                              final order = filteredList[index];
                              return _buildDeliveryCard(context, order);
                            },
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterPill(BuildContext context, WidgetRef ref, String label, int index, int selectedIndex) {
    final isSelected = selectedIndex == index;

    return Expanded(
      child: GestureDetector(
        onTap: () => ref.read(deliveriesProvider.notifier).setFilter(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected
                ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4)]
                : [],
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? AppTheme.obsidianslate : AppTheme.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeliveryCard(BuildContext context, DeliveryItem order) {
    Color statusBg = AppTheme.statusSearchingBg;
    Color statusText = AppTheme.statusSearchingText;

    if (order.status == 'DELIVERED') {
      statusBg = AppTheme.statusDeliveredBg;
      statusText = AppTheme.statusDeliveredText;
    } else if (order.status == 'PICKED_UP' || order.status == 'IN_TRANSIT') {
      statusBg = AppTheme.statusTransitBg;
      statusText = AppTheme.statusTransitText;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderSubtle),
        boxShadow: const [AppTheme.cardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Order ID & Status Pill
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Text('#${order.id.length > 8 ? order.id.substring(0, 8) : order.id}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textDark)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(6)),
                      child: Text('${order.vehicle} • ${order.distance}', style: const TextStyle(fontSize: 10, color: AppTheme.textMuted, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  order.status.replaceAll('_', ' '),
                  style: TextStyle(color: statusText, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const Divider(height: 18, color: AppTheme.borderSubtle),

          // Route Visual Connector
          Row(
            children: [
              Column(
                children: [
                  const Icon(Icons.circle, color: Color(0xFF10B981), size: 10),
                  Container(width: 2, height: 26, color: const Color(0xFFCBD5E1)),
                  const Icon(Icons.location_on, color: AppTheme.warmAmber, size: 14),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.pickupAddress, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textDark), overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 10),
                    Text(order.dropoffAddress, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textDark), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 18, color: AppTheme.borderSubtle),

          // Footer Action Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('₹${order.fare.toStringAsFixed(2)}', style: AppTheme.currencyStyle(fontSize: 18)),
              if (order.isActive)
                ElevatedButton.icon(
                  onPressed: () => context.go('/tracking/${order.id}'),
                  icon: const Icon(Icons.radar_rounded, size: 16),
                  label: const Text('Track Live', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.obsidianslate,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => context.go('/customer'),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Rebook', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textDark,
                    side: const BorderSide(color: AppTheme.borderSubtle),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
