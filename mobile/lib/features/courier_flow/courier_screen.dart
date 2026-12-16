import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/location/location_service.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';

final dioClientProvider = Provider((ref) => DioClient());

class CourierScreen extends ConsumerStatefulWidget {
  const CourierScreen({super.key});

  @override
  ConsumerState<CourierScreen> createState() => _CourierScreenState();
}

class _CourierScreenState extends ConsumerState<CourierScreen> {
  bool _isOnline = true;
  String _selectedVehicleType = '2-Wheeler';
  List<Map<String, dynamic>> _availableOffers = [];
  List<Map<String, dynamic>> _activeJobs = [];
  String? _claimingOrderId;
  bool _isLoading = false;
  StreamSubscription? _wsSub;

  static const List<String> _vehicleOptions = [
    '2-Wheeler',
    'Trucks & Tempo',
    'Packers & Movers',
  ];

  int _selectedDayFilterIndex = 0;

  List<Map<String, dynamic>> _dailyPerformanceLogs = [];

  @override
  void initState() {
    super.initState();
    _fetchActiveJobStatus();
    _fetchAvailableOrders();
    _fetchCourierStats();
    _syncCourierLocation();
    _initWebSocket();
  }

  Future<void> _fetchActiveJobStatus() async {
    try {
      final dio = ref.read(dioClientProvider).dio;
      final resp = await dio.get('/courier/active-job');
      if (mounted && resp.statusCode == 200) {
        final rawOrders = resp.data['orders'] as List?;
        final parsed = rawOrders != null
            ? rawOrders.map((e) => Map<String, dynamic>.from(e as Map)).toList()
            : (resp.data['order'] != null
                ? [Map<String, dynamic>.from(resp.data['order'] as Map)]
                : <Map<String, dynamic>>[]);
        setState(() {
          _activeJobs = parsed;
        });
      }
    } catch (_) {}
  }

  Future<void> _syncCourierLocation() async {
    if (!_isOnline) return;
    final pos = await LocationService().getCurrentLocation();
    if (pos != null) {
      try {
        await ref.read(dioClientProvider).dio.post('/courier/telemetry', data: {
          'lat': pos.latitude,
          'lng': pos.longitude,
          'vehicle_type': _selectedVehicleType,
        });
      } catch (_) {}
    }
  }

  Future<void> _fetchCourierStats() async {
    try {
      final dio = ref.read(dioClientProvider).dio;
      final resp = await dio.get('/courier/stats');
      if (resp.statusCode == 200 && resp.data['days'] != null) {
        final List raw = resp.data['days'];
        final parsed = raw.map((d) {
          final earningsPaise = (d['earnings_paise'] as num?)?.toDouble() ?? 0.0;
          final completed = (d['completed'] as num?)?.toInt() ?? 0;
          final intensity = (d['intensity'] as num?)?.toDouble() ?? 0.0;
          return {
            'date': d['date'] ?? 'Today',
            'fullDate': d['full_date'] ?? '',
            'hoursWorked': completed > 0 ? '$completed trips' : 'No trips',
            'earnings': '₹${(earningsPaise / 100.0).toStringAsFixed(2)}',
            'completed': '$completed',
            'rating': '—',
            'acceptance': '—',
            'intensity': intensity,
          };
        }).toList();
        if (mounted) {
          setState(() => _dailyPerformanceLogs = parsed);
        }
      }
    } catch (_) {}
  }

  void _initWebSocket() {
    final auth = ref.read(authProvider);
    final ws = WebSocketManager();
    ws.connect(
      userId: auth.userId.isNotEmpty ? auth.userId : 'courier',
      role: 'COURIER',
      token: auth.token,
      initialRoom: 'radar',
    );

    _wsSub = ws.messages.listen((msg) {
      if (!mounted) return;
      final type = msg['type'] as String?;
      if (type == 'new_order_offer') {
        final orderMap = msg['order'] as Map<String, dynamic>?;
        if (orderMap != null) {
          final orderId = (orderMap['id'] as String?) ?? (msg['order_id'] as String? ?? '');
          final distMeters = (msg['route_distance_meters'] as num?)?.toDouble() ??
              (orderMap['route_distance_meters'] as num?)?.toDouble() ??
              0.0;
          final distText = distMeters > 0 ? '${(distMeters / 1000.0).toStringAsFixed(1)} km' : 'Calculating...';
          final pickupAddr = (msg['pickup_address'] as String?) ??
              (orderMap['pickup_address'] as String?) ??
              'Pickup Location';
          final dropoffAddr = (msg['dropoff_address'] as String?) ??
              (orderMap['dropoff_address'] as String?) ??
              'Dropoff Location';

          _addOrUpdateOffer({
            'id': orderId,
            'status': 'SEARCHING',
            'package_type': orderMap['package_type'] ?? 'Small Parcel',
            'pickup_address': pickupAddr.isNotEmpty ? pickupAddr : 'Pickup Location',
            'dropoff_address': dropoffAddr.isNotEmpty ? dropoffAddr : 'Dropoff Location',
            'distance': distText,
            'courier_payout': (msg['courier_payout'] as num?)?.toDouble() ??
                (((orderMap['fare_paise'] as num?)?.toDouble() ?? 0.0) / 100.0 * 0.85),
          });
        } else {
          _fetchAvailableOrders();
        }
      } else if (type == 'offer_withdrawn' || type == 'offer_expired' || type == 'order_assigned') {
        final orderId = msg['order_id'] as String?;
        if (orderId != null) {
          setState(() {
            _availableOffers.removeWhere((o) => o['id'] == orderId);
          });
        } else {
          _fetchAvailableOrders();
        }
      }
    });
  }

  void _addOrUpdateOffer(Map<String, dynamic> offer) {
    if (!mounted) return;
    final orderId = offer['id'] as String;
    setState(() {
      _availableOffers.removeWhere((o) => o['id'] == orderId);
      _availableOffers.insert(0, offer);
    });
  }

  Future<void> _fetchAvailableOrders() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final dio = ref.read(dioClientProvider).dio;
      final response = await dio.get('/orders/available');
      if (response.statusCode == 200 && response.data['orders'] != null) {
        final List raw = response.data['orders'];
        final parsed = raw.map((item) {
          final id = (item['id'] as String?) ?? 'Order';
          final payout = (item['courier_payout'] as num?)?.toDouble() ?? 0.0;
          final pkgType = (item['package_type'] as String?) ?? 'Small Parcel';
          final pickupAddr = (item['pickup_address'] as String?) ?? '';
          final dropoffAddr = (item['dropoff_address'] as String?) ?? '';
          final distMeters = (item['route_distance_meters'] as num?)?.toDouble() ?? 0.0;
          final distKm = (item['distance_km'] as num?)?.toDouble() ?? (distMeters / 1000.0);

          return {
            'id': id,
            'status': (item['status'] as String?) ?? 'SEARCHING',
            'package_type': pkgType,
            'pickup_address': pickupAddr.isNotEmpty ? pickupAddr : 'Pickup Location',
            'dropoff_address': dropoffAddr.isNotEmpty ? dropoffAddr : 'Dropoff Location',
            'distance': distKm > 0 ? '${distKm.toStringAsFixed(1)} km' : '—',
            'courier_payout': payout,
          };
        }).toList();

        if (mounted) {
          setState(() {
            _availableOffers = parsed;
            _isLoading = false;
          });
        }
        return;
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _availableOffers = [];
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleOnlineStatus(bool online) async {
    setState(() => _isOnline = online);
    if (online) {
      _fetchActiveJobStatus();
      _fetchAvailableOrders();
      _syncCourierLocation();
    }
    try {
      final pos = online ? await LocationService().getCurrentLocation() : null;
      final dio = ref.read(dioClientProvider).dio;
      await dio.post('/courier/status', data: {
        'is_online': online,
        'vehicle_type': _selectedVehicleType,
        if (pos != null) 'lat': pos.latitude,
        if (pos != null) 'lng': pos.longitude,
      });
    } catch (_) {}
  }

  Future<void> _selectVehicle(String vehicle) async {
    setState(() => _selectedVehicleType = vehicle);
    if (_isOnline) {
      try {
        await ref.read(dioClientProvider).dio.post('/courier/status', data: {
          'is_online': true,
          'vehicle_type': vehicle,
        });
      } catch (_) {}
    }
  }

  Future<void> _claimOrder(String orderId) async {
    if (_claimingOrderId != null) return;
    setState(() => _claimingOrderId = orderId);
    try {
      final auth = ref.read(authProvider);
      final dio = ref.read(dioClientProvider).dio;
      await dio.post('/orders/$orderId/claim', data: {
        "courier_id": auth.userId.isNotEmpty ? auth.userId : "courier"
      });

      if (!mounted) return;

      setState(() {
        _claimingOrderId = null;
        _availableOffers.removeWhere((o) => o['id'] == orderId);
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Delivery claimed! Opening active job...'), backgroundColor: Color(0xFF059669)),
        );
        context.go('/courier/active');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _claimingOrderId = null);
      _fetchActiveJobStatus();
      _fetchAvailableOrders();
      String errorMsg = 'Unable to claim delivery.';
      if (e is DioException) {
        final serverErr = e.response?.data is Map ? (e.response?.data['error'] as String?) : null;
        if (serverErr != null && serverErr.isNotEmpty) {
          errorMsg = serverErr;
        } else if (e.response?.statusCode == 401 || e.response?.statusCode == 403) {
          errorMsg = 'Session unauthorized for Courier actions. Please switch role or sign in again.';
        } else if (e.response?.statusCode == 409) {
          errorMsg = 'This delivery has already been claimed by another partner.';
        }
      }
      if (mounted) {
        final isAlreadyActive = errorMsg.contains('active delivery') || errorMsg.contains('active job');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: AppTheme.obsidianslate,
            action: isAlreadyActive
                ? SnackBarAction(
                    label: 'Active Job',
                    textColor: AppTheme.warmAmber,
                    onPressed: () {
                      if (context.mounted) {
                        context.go('/courier/active');
                      }
                    },
                  )
                : null,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  Color _getPillColor(double intensity, bool isSelected) {
    if (intensity == 0.0) {
      return isSelected ? const Color(0xFF334155) : const Color(0xFF0F172A);
    }
    if (intensity >= 0.8) {
      return AppTheme.warmAmber;
    } else if (intensity >= 0.4) {
      return const Color(0xFFF59E0B);
    }
    return const Color(0xFFFBBF24);
  }

  @override
  Widget build(BuildContext context) {
    final activePerf = _dailyPerformanceLogs.isNotEmpty
        ? _dailyPerformanceLogs[_selectedDayFilterIndex.clamp(0, _dailyPerformanceLogs.length - 1)]
        : {
            'date': 'Today',
            'fullDate': 'Loading...',
            'hoursWorked': '—',
            'earnings': '₹0.00',
            'completed': '0',
            'rating': '—',
            'acceptance': '—',
            'intensity': 0.0,
          };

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
              title: const Text('Courier Dispatch Radar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.textDark)),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Courier Header Dashboard Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [AppTheme.cardShadow],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Courier Partner Mode', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold)),
                            Switch(
                              value: _isOnline,
                              activeThumbColor: AppTheme.warmAmber,
                              activeTrackColor: Colors.white24,
                              onChanged: _toggleOnlineStatus,
                            ),
                          ],
                        ),
                        Text(
                          _isOnline ? "You're Online" : "You're Offline",
                          style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isOnline ? "Scanning nearby 5km radius for $_selectedVehicleType offers." : "Go online to receive nearby delivery dispatches.",
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        // Vehicle Selector Chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _vehicleOptions.map((v) {
                              final selected = _selectedVehicleType == v;
                              return GestureDetector(
                                onTap: () => _selectVehicle(v),
                                child: Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: selected ? AppTheme.warmAmber : Colors.white10,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    v,
                                    style: TextStyle(
                                      color: selected ? AppTheme.obsidianslate : Colors.white70,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Divider(height: 1, color: Colors.white12),
                        const SizedBox(height: 14),

                        // Work Log History Chips
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Work Log History:', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold)),
                            Flexible(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: List.generate(_dailyPerformanceLogs.length, (index) {
                                    final isSelected = _selectedDayFilterIndex == index;
                                    final item = _dailyPerformanceLogs[index];
                                    final intensity = item['intensity'] as double;
                                    final pillColor = _getPillColor(intensity, isSelected);

                                    return GestureDetector(
                                      onTap: () => setState(() => _selectedDayFilterIndex = index),
                                      child: Container(
                                        margin: const EdgeInsets.only(left: 6),
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: pillColor,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: isSelected ? Colors.white : Colors.transparent,
                                            width: isSelected ? 1.5 : 0,
                                          ),
                                        ),
                                        child: Text(
                                          item['date'] as String,
                                          style: TextStyle(
                                            color: intensity == 0.0 ? Colors.white60 : Colors.black87,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Selected Day Performance Row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _statItem(activePerf['earnings'] as String, 'Net Earnings'),
                            _statItem(activePerf['completed'] as String, 'Completed'),
                            _statItem(activePerf['rating'] as String, 'Rating'),
                            _statItem(activePerf['acceptance'] as String, 'Acceptance'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (_activeJobs.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [AppTheme.cardShadow],
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.delivery_dining_rounded, color: Colors.white, size: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_activeJobs.length} Active ${_activeJobs.length == 1 ? 'Delivery' : 'Deliveries'} in Batch',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                                Text(
                                  _activeJobs.length < 5
                                      ? 'You can accept up to ${5 - _activeJobs.length} more parcel(s) on this trip'
                                      : 'Batch capacity reached (5/5 parcels)',
                                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () => context.go('/courier/active'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF059669),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: const Text('Manage', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 2. Incoming Live Offers Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Live Dispatch Radar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.textDark)),
                      if (_isOnline)
                        IconButton(
                          icon: const Icon(Icons.refresh_rounded, size: 20, color: AppTheme.obsidianslate),
                          onPressed: _fetchAvailableOrders,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 3. Real Available Offers or Clean Scanning State
                  if (!_isOnline) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.borderSubtle),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.cloud_off_rounded, size: 40, color: AppTheme.textMuted),
                          SizedBox(height: 10),
                          Text('You are Currently Offline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textDark)),
                          SizedBox(height: 4),
                          Text('Toggle the online switch above to start receiving live delivery offers.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                        ],
                      ),
                    ),
                  ] else if (_isLoading) ...[
                    const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: AppTheme.obsidianslate))),
                  ] else if (_availableOffers.isNotEmpty) ...[
                    ..._availableOffers.map((offer) => _buildOfferCard(offer)),
                  ] else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.borderSubtle),
                        boxShadow: const [AppTheme.cardShadow],
                      ),
                      child: const Column(
                        children: [
                          SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: AppTheme.obsidianslate),
                          ),
                          SizedBox(height: 12),
                          Text('Scanning for nearby deliveries...', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textDark)),
                          SizedBox(height: 4),
                          Text('Stay online to receive real-time MongoDB dispatch offers.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOfferCard(Map<String, dynamic> offer) {
    final id = offer['id'] as String;
    final payout = (offer['courier_payout'] as num?)?.toDouble() ?? 0.0;
    final vehicle = offer['package_type'] as String? ?? 'Parcel';
    final pickupAddr = offer['pickup_address'] as String? ?? 'Pickup Location';
    final dropoffAddr = offer['dropoff_address'] as String? ?? 'Dropoff Location';
    final distance = offer['distance'] as String? ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.warmAmber, width: 1.5),
        boxShadow: const [AppTheme.cardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppTheme.statusSearchingBg, borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    distance.isNotEmpty ? 'NEW OFFER • $vehicle • $distance' : 'NEW OFFER • $vehicle',
                    style: const TextStyle(color: AppTheme.statusSearchingText, fontSize: 10, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text('₹${payout.toStringAsFixed(2)}', style: AppTheme.currencyStyle(fontSize: 20, color: const Color(0xFF059669))),
            ],
          ),
          const SizedBox(height: 10),
          Text('Order #${id.length > 8 ? id.substring(0, 8) : id}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textDark)),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.circle, color: Color(0xFF10B981), size: 10),
              const SizedBox(width: 8),
              Expanded(child: Text('Pickup: $pickupAddr', style: const TextStyle(fontSize: 12, color: AppTheme.textDark), overflow: TextOverflow.ellipsis)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.location_on, color: AppTheme.warmAmber, size: 12),
              const SizedBox(width: 8),
              Expanded(child: Text('Drop-off: $dropoffAddr', style: const TextStyle(fontSize: 12, color: AppTheme.textDark), overflow: TextOverflow.ellipsis)),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: (_activeJobs.length >= 5 || _claimingOrderId != null) ? null : () => _claimOrder(id),
              icon: _claimingOrderId == id
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.bolt_rounded, color: AppTheme.warmAmber, size: 18),
              label: Text(
                _activeJobs.length >= 5
                    ? 'Batch Full (5/5 Parcels)'
                    : (_claimingOrderId == id ? 'Claiming...' : (_activeJobs.isNotEmpty ? 'Add to Delivery Batch' : 'Accept Delivery')),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.obsidianslate,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statItem(String value, String label) {
    return Flexible(
      child: Column(
        children: [
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
