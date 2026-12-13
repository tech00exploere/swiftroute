import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/network/dio_client.dart';

final dioClientProvider = Provider((ref) => DioClient());

class DeliveryItem {
  final String id;
  final String status; // IN_TRANSIT, DELIVERED, SEARCHING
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

  bool get isActive => status == 'IN_TRANSIT' || status == 'SEARCHING' || status == 'COURIER_ASSIGNED';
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

  DeliveriesNotifier(this.dio)
      : super(DeliveriesState(
          orders: _mockInitialOrders,
          selectedFilterIndex: 0,
          isLoading: false,
        )) {
    fetchOrders();
  }

  static final List<DeliveryItem> _mockInitialOrders = [
    DeliveryItem(
      id: '650123456789',
      status: 'IN_TRANSIT',
      pickupAddress: 'Central Hub, M.G. Road, Bangalore',
      dropoffAddress: 'Indiranagar 100ft Rd, Bangalore',
      distance: '6.4 km',
      dateTime: 'Today, 6:45 PM',
      fare: 130.00,
      vehicle: '2-Wheeler',
      packageCategory: 'Small Parcel',
    ),
    DeliveryItem(
      id: '650198765432',
      status: 'DELIVERED',
      pickupAddress: 'Koramangala 5th Block, Bangalore',
      dropoffAddress: 'HSR Layout Sector 2, Bangalore',
      distance: '4.2 km',
      dateTime: 'Yesterday, 2:15 PM',
      fare: 95.00,
      vehicle: '2-Wheeler',
      packageCategory: 'Documents',
    ),
    DeliveryItem(
      id: '650111223344',
      status: 'DELIVERED',
      pickupAddress: 'Whitefield Main Rd, Bangalore',
      dropoffAddress: 'Marathahalli Bridge, Bangalore',
      distance: '8.1 km',
      dateTime: '10 Dec 2026, 11:30 AM',
      fare: 240.00,
      vehicle: 'Trucks & Tempo',
      packageCategory: 'Medium Box',
    ),
  ];

  void setFilter(int index) {
    state = state.copyWith(selectedFilterIndex: index);
  }

  Future<void> fetchOrders() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final response = await dio.get('/orders');
      final List raw = response.data['orders'] ?? [];
      if (raw.isNotEmpty) {
        final parsed = raw.map((item) {
          return DeliveryItem(
            id: item['id'] ?? '65012345',
            status: item['status'] ?? 'IN_TRANSIT',
            pickupAddress: item['pickup_address'] ?? 'Central Hub, M.G. Road',
            dropoffAddress: item['dropoff_address'] ?? 'Indiranagar 100ft Rd',
            distance: '${((item['fare_paise'] ?? 13000) / 2000).toStringAsFixed(1)} km',
            dateTime: 'Today, 6:45 PM',
            fare: ((item['fare_paise'] ?? 13000) / 100).toDouble(),
            vehicle: item['package_type'] ?? '2-Wheeler',
            packageCategory: item['package_type'] ?? 'Small Parcel',
          );
        }).toList();
        state = state.copyWith(orders: parsed, isLoading: false);
      } else {
        state = state.copyWith(orders: _mockInitialOrders, isLoading: false);
      }
    } catch (_) {
      state = state.copyWith(orders: _mockInitialOrders, isLoading: false);
    }
  }
}

class DeliveriesScreen extends ConsumerWidget {
  const DeliveriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgSoft = Color(0xFFF1F5F9);
    final deliveriesState = ref.watch(deliveriesProvider);
    final notifier = ref.read(deliveriesProvider.notifier);

    final filteredList = deliveriesState.filteredOrders;

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        decoration: BoxDecoration(
          color: bgSoft,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Scaffold(
            backgroundColor: bgSoft,
            appBar: AppBar(
              title: Row(
                children: [
                  const Text('My Deliveries', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF0F172A))),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: brandBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${deliveriesState.orders.length}',
                      style: const TextStyle(color: brandBlue, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: Column(
              children: [
                // Segmented Filter Bar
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

                // Pull-to-refresh List View
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: notifier.fetchOrders,
                    color: brandBlue,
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
                                      const Icon(Icons.inbox_outlined, size: 64, color: Color(0xFF94A3B8)),
                                      const SizedBox(height: 16),
                                      const Text('No Deliveries Found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                                      const SizedBox(height: 6),
                                      const Text('You have no deliveries matching the selected filter.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF64748B), fontSize: 13)),
                                      const SizedBox(height: 20),
                                      ElevatedButton.icon(
                                        key: const Key('book_first_delivery_btn'),
                                        onPressed: () => context.go('/customer'),
                                        icon: const Icon(Icons.add_location_alt_outlined),
                                        label: const Text('Book Your First Delivery', style: TextStyle(fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: brandBlue,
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
    const brandBlue = Color(0xFF1D4ED8);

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
              color: isSelected ? brandBlue : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeliveryCard(BuildContext context, DeliveryItem order) {
    const brandBlue = Color(0xFF1D4ED8);

    final statusBg = order.isActive ? const Color(0xFFDBEAFE) : const Color(0xFFDCFCE7);
    final statusColor = order.isActive ? brandBlue : const Color(0xFF059669);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Order ID & Status Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Text('#${order.id.length > 8 ? order.id.substring(0, 8) : order.id}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(6)),
                        child: Text('${order.vehicle} · ${order.packageCategory}', style: const TextStyle(fontSize: 10, color: Color(0xFF64748B), fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                      ),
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
                  style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: Color(0xFFF1F5F9)),

          // Route Timeline
          Row(
            children: [
              Column(
                children: [
                  const Icon(Icons.circle, color: Color(0xFF10B981), size: 12),
                  Container(width: 2, height: 28, color: const Color(0xFFCBD5E1)),
                  const Icon(Icons.location_on, color: Color(0xFFEF4444), size: 14),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.pickupAddress, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF0F172A)), overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 12),
                    Text(order.dropoffAddress, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF0F172A)), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('${order.distance} · ${order.dateTime}', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
          const Divider(height: 20, color: Color(0xFFF1F5F9)),

          // Footer Action Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('₹${order.fare.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              if (order.isActive)
                ElevatedButton.icon(
                  onPressed: () => context.go('/tracking/${order.id}'),
                  icon: const Icon(Icons.radar, size: 16),
                  label: const Text('Track Live', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brandBlue,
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
                    foregroundColor: const Color(0xFF0F172A),
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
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
