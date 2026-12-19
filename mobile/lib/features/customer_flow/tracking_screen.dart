import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../core/location/route_service.dart';
import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/components.dart';
import '../../core/websocket/ws_manager.dart';
import '../../features/auth/auth_controller.dart';
import '../../widgets/live_delivery_map.dart';

final trackingStateProvider = StateNotifierProvider.family<TrackingNotifier, TrackingState, String>(
  (ref, orderId) {
    final auth = ref.read(authProvider);
    return TrackingNotifier(orderId, userId: auth.userId, token: auth.token);
  },
);

class TrackingState {
  final int stage; // 0: Searching, 1: Courier Assigned, 2: Picked Up, 3: Delivered
  final String etaText;
  final LatLng courierPos;
  final double courierHeading;
  final LatLng pickupPos;
  final LatLng dropoffPos;
  final bool isWsConnected;
  final List<LatLng> roadRoutePoints;
  final String courierName;
  final String courierVehicle;
  final String courierPhone;
  final String courierRating;
  final String pickupOtp;
  final String dropoffOtp;

  TrackingState({
    required this.stage,
    required this.etaText,
    required this.courierPos,
    this.courierHeading = 0.0,
    required this.pickupPos,
    required this.dropoffPos,
    required this.isWsConnected,
    this.roadRoutePoints = const [],
    this.courierName = 'Searching for Partner...',
    this.courierVehicle = 'Nearby Dispatch Radius',
    this.courierPhone = '',
    this.courierRating = 'Verified Partner',
    this.pickupOtp = '----',
    this.dropoffOtp = '----',
  });

  TrackingState copyWith({
    int? stage,
    String? etaText,
    LatLng? courierPos,
    double? courierHeading,
    LatLng? pickupPos,
    LatLng? dropoffPos,
    bool? isWsConnected,
    List<LatLng>? roadRoutePoints,
    String? courierName,
    String? courierVehicle,
    String? courierPhone,
    String? courierRating,
    String? pickupOtp,
    String? dropoffOtp,
  }) {
    return TrackingState(
      stage: stage ?? this.stage,
      etaText: etaText ?? this.etaText,
      courierPos: courierPos ?? this.courierPos,
      courierHeading: courierHeading ?? this.courierHeading,
      pickupPos: pickupPos ?? this.pickupPos,
      dropoffPos: dropoffPos ?? this.dropoffPos,
      isWsConnected: isWsConnected ?? this.isWsConnected,
      roadRoutePoints: roadRoutePoints ?? this.roadRoutePoints,
      courierName: courierName ?? this.courierName,
      courierVehicle: courierVehicle ?? this.courierVehicle,
      courierPhone: courierPhone ?? this.courierPhone,
      courierRating: courierRating ?? this.courierRating,
      pickupOtp: pickupOtp ?? this.pickupOtp,
      dropoffOtp: dropoffOtp ?? this.dropoffOtp,
    );
  }
}

class TrackingNotifier extends StateNotifier<TrackingState> {
  final String orderId;
  final String userId;
  final String? token;
  StreamSubscription? _wsSub;
  StreamSubscription? _connSub;
  final WebSocketManager _wsManager = WebSocketManager();
  final RouteService _routeService = RouteService();
  DateTime? _lastRouteRefresh;

  TrackingNotifier(this.orderId, {this.userId = '', this.token})
      : super(TrackingState(
          stage: 0,
          etaText: 'Searching...',
          courierPos: const LatLng(0, 0),
          pickupPos: const LatLng(0, 0),
          dropoffPos: const LatLng(0, 0),
          isWsConnected: false,
        )) {
    _fetchOrderDetails();
    _initWebSocket();
  }

  Future<void> _fetchOSRMRoute(LatLng origin, LatLng destination) async {
    final route = await _routeService.fetchRoadRoute(
      origin: origin,
      destination: destination,
    );
    if (route != null && route.points.isNotEmpty) {
      final mins = (route.durationSeconds / 60).round();
      state = state.copyWith(
        roadRoutePoints: route.points,
        etaText: '$mins mins',
      );
    }
  }

  Future<void> _fetchOrderDetails() async {
    try {
      final dio = DioClient().dio;
      final response = await dio.get('/orders/$orderId');
      if (response.statusCode == 200 && response.data['order'] != null) {
        final order = response.data['order'];
        final status = (order['status'] as String?) ?? 'SEARCHING';
        final pOtp = (order['pickup_otp'] as String?) ?? '----';
        final dOtp = (order['dropoff_otp'] as String?) ?? '----';

        final pCoords = order['pickup_location']?['coordinates'] as List?;
        final dCoords = order['dropoff_location']?['coordinates'] as List?;

        LatLng pPos = state.pickupPos;
        LatLng dPos = state.dropoffPos;

        if (pCoords != null && pCoords.length >= 2) {
          pPos = LatLng((pCoords[1] as num).toDouble(), (pCoords[0] as num).toDouble());
        }
        if (dCoords != null && dCoords.length >= 2) {
          dPos = LatLng((dCoords[1] as num).toDouble(), (dCoords[0] as num).toDouble());
        }

        int targetStage = 0;
        if (status == 'ASSIGNED' || status == 'ACCEPTED') targetStage = 1;
        if (status == 'PICKED_UP' || status == 'IN_TRANSIT') targetStage = 2;
        if (status == 'DELIVERED') targetStage = 3;

        final courierData = order['courier'] as Map<String, dynamic>?;
        final cName = courierData?['name'] as String? ?? (targetStage > 0 ? 'Courier Assigned' : 'Searching for Partner...');
        final cVehicle = courierData?['vehicle'] as String? ?? (targetStage > 0 ? 'Live Fleet Partner' : 'Nearby 5km Fleet');
        final cPhone = courierData?['phone'] as String? ?? '';

        state = state.copyWith(
          stage: targetStage,
          pickupPos: pPos,
          dropoffPos: dPos,
          courierPos: targetStage == 0 ? pPos : state.courierPos,
          pickupOtp: pOtp,
          dropoffOtp: dOtp,
          courierName: cName,
          courierVehicle: cVehicle,
          courierPhone: cPhone,
        );

        _fetchOSRMRoute(pPos, dPos);
      }
    } catch (_) {}
  }

  void _initWebSocket() {
    _wsManager.connect(
      userId: userId.isNotEmpty ? userId : 'customer',
      role: 'CUSTOMER',
      token: token,
      initialRoom: orderId,
    );

    _connSub = _wsManager.connectionState.listen((connected) {
      state = state.copyWith(isWsConnected: connected);
    });

    _wsSub = _wsManager.messages.listen((msg) {
      final type = msg['type'] as String?;
      if (type == 'gps_update') {
        final lat = (msg['lat'] as num?)?.toDouble();
        final lng = (msg['lng'] as num?)?.toDouble();
        final heading = (msg['heading'] as num?)?.toDouble() ?? state.courierHeading;
        if (lat != null && lng != null) {
          final newPos = LatLng(lat, lng);
          state = state.copyWith(courierPos: newPos, courierHeading: heading);
          _maybeRefreshLiveRouteAndETA(newPos);
        }
      } else if (type == 'order_assigned' || type == 'order_accepted') {
        _fetchOrderDetails();
      } else if (type == 'pickup_verified' || type == 'PICKED_UP') {
        state = state.copyWith(stage: 2);
        _lastRouteRefresh = null;
        _maybeRefreshLiveRouteAndETA(state.courierPos);
      } else if (type == 'delivery_completed' || type == 'DELIVERED') {
        state = state.copyWith(stage: 3, etaText: 'Delivered');
      } else if (type == 'delivery_event') {
        final status = msg['status'] as String?;
        if (status == 'PICKED_UP') {
          state = state.copyWith(stage: 2);
          _lastRouteRefresh = null;
          _maybeRefreshLiveRouteAndETA(state.courierPos);
        }
        if (status == 'DELIVERED') state = state.copyWith(stage: 3, etaText: 'Delivered');
      }
    });
  }

  void _maybeRefreshLiveRouteAndETA(LatLng courierPos) {
    if (courierPos.latitude == 0 || courierPos.longitude == 0) return;
    if (state.stage == 0 || state.stage >= 3) return;

    final now = DateTime.now();
    if (_lastRouteRefresh != null && now.difference(_lastRouteRefresh!).inSeconds < 12) {
      return;
    }
    _lastRouteRefresh = now;

    final target = state.stage == 1 ? state.pickupPos : state.dropoffPos;
    if (target.latitude != 0 && target.longitude != 0) {
      _fetchOSRMRoute(courierPos, target);
    }
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _connSub?.cancel();
    super.dispose();
  }
}

class TrackingScreen extends ConsumerWidget {
  const TrackingScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const brandBlue = Color(0xFF1D4ED8);
    final isDark = AppTheme.isDark(context);
    final trackingState = ref.watch(trackingStateProvider(orderId));

    final stageTitles = [
      'Searching for Nearby Partner',
      'Courier Partner Assigned',
      'Picked Up (In Transit)',
      'Delivered Successfully',
    ];

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: Text(
          'Live Tracking #${orderId.length > 8 ? orderId.substring(0, 8) : orderId}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        backgroundColor: AppTheme.cardColor(context),
        foregroundColor: AppTheme.titleColor(context),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/customer'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'Share Live Link',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Live tracking link copied to clipboard!'), backgroundColor: brandBlue),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: AppTheme.maxContentWidth),
          color: AppTheme.canvasColor(context),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Live ETA & Status Stepper Header Card (paired Hero transition from Deliveries card)
                Hero(
                  tag: 'order-card-$orderId',
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0F172A).withValues(alpha: 0.18),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('ESTIMATED ARRIVAL', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.8)),
                                    const SizedBox(height: 2),
                                    Text(
                                      trackingState.etaText,
                                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: trackingState.stage == 3 ? const Color(0xFF059669) : brandBlue,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  stageTitles[trackingState.stage],
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // 4-Stage Progress Stepper Bar
                          Row(
                            children: List.generate(4, (index) {
                              final isCompleted = index <= trackingState.stage;
                              return Expanded(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 240),
                                  height: 4,
                                  margin: const EdgeInsets.symmetric(horizontal: 2),
                                  decoration: BoxDecoration(
                                    color: isCompleted ? AppTheme.skyAccent : Colors.white24,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 14),

                          // Live WebSocket Connection Status Badge
                          Row(
                            children: [
                              LivePulseDot(
                                color: trackingState.isWsConnected ? AppTheme.emeraldLight : AppTheme.accentOrangeLight,
                                size: 7,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  trackingState.isWsConnected ? 'Live Telemetry Stream Connected' : 'Connecting Telemetry Stream...',
                                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, fontWeight: FontWeight.w500),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 2. Turn-by-Turn OSRM Interactive Route Map (Geoapify Tiles)
                Container(
                  height: 270,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.borderColor(context)),
                    boxShadow: isDark
                        ? const []
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: LiveDeliveryMap(
                      courierLocation: trackingState.courierPos,
                      courierHeading: trackingState.courierHeading,
                      destinationLocation: trackingState.stage == 1
                          ? trackingState.pickupPos
                          : trackingState.dropoffPos,
                      routePoints: trackingState.roadRoutePoints,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 3. Dynamic Courier Partner Profile Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.cardColor(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 26,
                        backgroundColor: brandBlue,
                        child: Icon(Icons.person, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    trackingState.courierName,
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.titleColor(context)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (trackingState.stage > 0)
                                  const Icon(Icons.verified, color: Color(0xFF10B981), size: 16),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(trackingState.courierVehicle, style: TextStyle(color: AppTheme.mutedColor(context), fontSize: 12), overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.star_rounded, color: AppTheme.highContrastAmber, size: 16),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    trackingState.courierRating,
                                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: AppTheme.mutedColor(context)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Calling courier partner (${trackingState.courierPhone})...'), backgroundColor: const Color(0xFF10B981)),
                          );
                        },
                        icon: const Icon(Icons.phone_in_talk, color: Color(0xFF10B981)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 4. Delivery Verification OTP Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF172554) : const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: isDark ? const Color(0xFF1D4ED8) : const Color(0xFFBFDBFE)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              trackingState.stage >= 2 ? 'Drop-Off Verification OTP' : 'Pickup Verification OTP',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : const Color(0xFF1E3A8A)),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text('Share with courier upon receipt', style: TextStyle(color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF3B82F6), fontSize: 11), overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: context.palette.telemetryBlue,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          trackingState.stage >= 2 ? trackingState.dropoffOtp : trackingState.pickupOtp,
                          style: AppTheme.otpCodeStyle(fontSize: 20, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Back to Customer Home Button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: () => context.go('/customer'),
                    icon: const Icon(Icons.home_outlined),
                    label: const Text('Back to Customer Home', style: TextStyle(fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.titleColor(context),
                      side: BorderSide(color: AppTheme.borderColor(context)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
}
