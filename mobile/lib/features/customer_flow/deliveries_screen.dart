import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';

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
  final authSlice = ref.watch(
    authProvider.select((a) => (a.isAuthenticated, a.userId, a.role, a.token)),
  );
  return DeliveriesNotifier(dio, isAuthenticated: authSlice.$1);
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
  final bool isAuthenticated;
  StreamSubscription? _wsSub;

  DeliveriesNotifier(this.dio, {this.isAuthenticated = false})
      : super(DeliveriesState(
          orders: [],
          selectedFilterIndex: 0,
          isLoading: false,
        )) {
    if (isAuthenticated) {
      fetchOrders();
      _listenWebSocket();
    }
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

  void clearOrders() {
    state = DeliveriesState(
      orders: const [],
      selectedFilterIndex: 0,
      isLoading: false,
    );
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
      if (!mounted) return;
      state = state.copyWith(
        orders: [],
        isLoading: false,
        error: 'Unable to load deliveries. Pull down or tap Retry.',
      );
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
    final isDark = AppTheme.isDark(context);

    final filteredList = deliveriesState.filteredOrders;

    return ColoredBox(
      color: AppTheme.canvasColor(context),
      child: Column(
        children: [
          // Constrained Sub-Header + Segmented Control (aligned with 720px content column)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppTheme.cardColor(context),
              border: Border(bottom: BorderSide(color: AppTheme.borderColor(context))),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AppTheme.maxContentWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Row(
                        children: [
                          Text(
                            'My Deliveries',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: AppTheme.titleColor(context),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: (isDark ? AppTheme.highContrastAmber : AppTheme.obsidianslate).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${deliveriesState.orders.length}',
                              style: TextStyle(
                                color: isDark ? AppTheme.highContrastAmber : AppTheme.obsidianslate,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppTheme.subtleColor(context),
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
                  ],
                ),
              ),
            ),
          ),

          // Pull-to-refresh Order List
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AppTheme.maxContentWidth),
                child: RefreshIndicator(
                  onRefresh: notifier.fetchOrders,
                  color: isDark ? AppTheme.highContrastAmber : AppTheme.obsidianslate,
                  child: deliveriesState.isLoading && filteredList.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                          children: const [
                            SkeletonCard(height: 136),
                            SkeletonCard(height: 136),
                            SkeletonCard(height: 136),
                          ],
                        )
                      : filteredList.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 36, 16, 96),
                              children: [
                                deliveriesState.error != null
                                    ? EmptyStateCard(
                                        icon: Icons.cloud_off_rounded,
                                        title: 'Could Not Load Deliveries',
                                        subtitle: deliveriesState.error!,
                                        actionLabel: 'Retry Loading',
                                        actionIcon: Icons.refresh_rounded,
                                        onAction: notifier.fetchOrders,
                                      )
                                    : EmptyStateCard(
                                        icon: Icons.inbox_outlined,
                                        title: 'No Deliveries Found',
                                        subtitle: 'You have no active or past deliveries in this tab yet.',
                                        actionLabel: 'Book Your First Delivery',
                                        actionIcon: Icons.add_location_alt_outlined,
                                        onAction: () => context.go('/customer'),
                                      ),
                              ],
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                              itemCount: filteredList.length,
                              itemBuilder: (context, index) {
                                final order = filteredList[index];
                                return _buildDeliveryCard(context, order);
                              },
                            ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPill(BuildContext context, WidgetRef ref, String label, int index, int selectedIndex) {
    final isSelected = selectedIndex == index;
    final isDark = AppTheme.isDark(context);

    return Expanded(
      child: GestureDetector(
        onTap: () => ref.read(deliveriesProvider.notifier).setFilter(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? AppTheme.darkCanvasBg : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected && !isDark
                ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4)]
                : [],
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected
                  ? (isDark ? AppTheme.highContrastAmber : AppTheme.obsidianslate)
                  : AppTheme.mutedColor(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeliveryCard(BuildContext context, DeliveryItem order) {
    final isDark = AppTheme.isDark(context);
    final p = context.palette;

    return Hero(
      tag: 'order-card-${order.id}',
      child: Material(
        color: Colors.transparent,
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.border),
            boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Order ID & Live Pulsing Status Pill
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Text(
                          '#${order.id.length > 8 ? order.id.substring(0, 8) : order.id}',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: p.textPrimary),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(color: p.subtleSurface, borderRadius: BorderRadius.circular(6)),
                            child: Text(
                              '${order.vehicle} • ${order.distance}',
                              style: TextStyle(fontSize: 10.5, color: p.textSecondary, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  DeliveryStatusBadge(status: order.status),
                ],
              ),
              Divider(height: 18, color: p.border),

              // Route Visual Connector
              Row(
                children: [
                  Column(
                    children: [
                      const Icon(Icons.circle, color: AppTheme.emeraldLight, size: 10),
                      Container(width: 2, height: 26, color: p.border),
                      Icon(Icons.location_on_rounded, color: p.brandPrimary, size: 14),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(order.pickupAddress, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary), overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 10),
                        Text(order.dropoffAddress, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary), overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              ),
              Divider(height: 18, color: p.border),

              // Footer Action Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('₹${order.fare.toStringAsFixed(2)}', style: AppTheme.currencyStyle(fontSize: 18, color: p.textPrimary)),
                  if (order.isActive)
                    ElevatedButton.icon(
                      onPressed: () => context.go('/tracking/${order.id}'),
                      icon: const Icon(Icons.radar_rounded, size: 16),
                      label: const Text('Track Live', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.brandPrimary,
                        foregroundColor: p.onBrandPrimary,
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                        foregroundColor: p.textPrimary,
                        side: BorderSide(color: p.border),
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
