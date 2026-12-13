import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

final trackingStateProvider = StateNotifierProvider.family<TrackingNotifier, TrackingState, String>(
  (ref, orderId) => TrackingNotifier(orderId),
);

class TrackingState {
  final int stage; // 0: Searching, 1: Courier Assigned, 2: Picked Up, 3: Delivered
  final String etaText;
  final LatLng courierPos;
  final bool isWsConnected;

  TrackingState({
    required this.stage,
    required this.etaText,
    required this.courierPos,
    required this.isWsConnected,
  });

  TrackingState copyWith({
    int? stage,
    String? etaText,
    LatLng? courierPos,
    bool? isWsConnected,
  }) {
    return TrackingState(
      stage: stage ?? this.stage,
      etaText: etaText ?? this.etaText,
      courierPos: courierPos ?? this.courierPos,
      isWsConnected: isWsConnected ?? this.isWsConnected,
    );
  }
}

class TrackingNotifier extends StateNotifier<TrackingState> {
  final String orderId;
  StreamSubscription? _wsSub;

  static final LatLng pickupPoint = LatLng(12.9716, 77.5946);
  static final LatLng midPoint = LatLng(12.9534, 77.6095);
  static final LatLng dropoffPoint = LatLng(12.9352, 77.6245);

  TrackingNotifier(this.orderId)
      : super(TrackingState(
          stage: 1,
          etaText: '14 mins',
          courierPos: LatLng(12.9716, 77.5946),
          isWsConnected: false,
        ));

  void advanceStageSimulated() {
    final nextStage = (state.stage + 1) % 4;
    advanceToStage(nextStage);
  }

  void advanceToStage(int nextStage) {
    String eta;
    LatLng newPos;

    switch (nextStage) {
      case 0:
        eta = 'Searching...';
        newPos = pickupPoint;
        break;
      case 1:
        eta = '14 mins';
        newPos = pickupPoint;
        break;
      case 2:
        eta = '8 mins';
        newPos = midPoint;
        break;
      case 3:
        eta = 'Delivered';
        newPos = dropoffPoint;
        break;
      default:
        eta = '14 mins';
        newPos = pickupPoint;
    }

    state = state.copyWith(
      stage: nextStage,
      etaText: eta,
      courierPos: newPos,
    );
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }
}

class TrackingScreen extends ConsumerWidget {
  const TrackingScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgSoft = Color(0xFFF1F5F9);
    final trackingState = ref.watch(trackingStateProvider(orderId));
    final notifier = ref.read(trackingStateProvider(orderId).notifier);

    final pickupPoint = TrackingNotifier.pickupPoint;
    final dropoffPoint = TrackingNotifier.dropoffPoint;

    final routePolyline = [
      pickupPoint,
      TrackingNotifier.midPoint,
      dropoffPoint,
    ];

    final stageTitles = [
      'Searching',
      'Courier Assigned',
      'Picked Up (In Transit)',
      'Delivered',
    ];

    return Scaffold(
      backgroundColor: bgSoft,
      appBar: AppBar(
        title: Text(
          'Live Tracking #${orderId.length > 8 ? orderId.substring(0, 8) : orderId}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Live ETA & Status Stepper Header Card
                  Container(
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
                              child: Container(
                                height: 4,
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                decoration: BoxDecoration(
                                  color: isCompleted ? const Color(0xFF38BDF8) : Colors.white24,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 14),

                        // Simulation Pill for Portfolio Demo
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                trackingState.isWsConnected ? '🟢 Live WebSocket Stream' : '🟡 Simulated Telemetry',
                                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              key: const Key('simulate_next_stage_btn'),
                              onTap: notifier.advanceStageSimulated,
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade400.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.amber.shade300, width: 1),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.bolt_rounded, color: Colors.amber, size: 14),
                                    SizedBox(width: 4),
                                    Text('Simulate Next Stage', style: TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Interactive Route Map (flutter_map)
                  Container(
                    height: 250,
                    decoration: BoxDecoration(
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
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: FlutterMap(
                        options: MapOptions(
                          initialCenter: LatLng(12.9534, 77.6095),
                          initialZoom: 12.5,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.swiftroute.app',
                          ),
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: routePolyline,
                                strokeWidth: 4.0,
                                color: brandBlue,
                              ),
                            ],
                          ),
                          MarkerLayer(
                            markers: [
                              // Pickup Marker
                              Marker(
                                point: pickupPoint,
                                width: 36,
                                height: 36,
                                child: const Icon(Icons.location_pin, color: Color(0xFF10B981), size: 36),
                              ),
                              // Dropoff Marker
                              Marker(
                                point: dropoffPoint,
                                width: 36,
                                height: 36,
                                child: const Icon(Icons.location_pin, color: Color(0xFFEF4444), size: 36),
                              ),
                              // Moving Courier Marker
                              Marker(
                                point: trackingState.courierPos,
                                width: 42,
                                height: 42,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(
                                    color: brandBlue,
                                    shape: BoxShape.circle,
                                    boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 6)],
                                  ),
                                  child: const Icon(Icons.two_wheeler, color: Colors.white, size: 22),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. Courier Partner Profile Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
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
                              const Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Rajesh Kumar',
                                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  SizedBox(width: 6),
                                  Icon(Icons.verified, color: Color(0xFF10B981), size: 16),
                                ],
                              ),
                              const SizedBox(height: 2),
                              const Text('Honda Activa · KA-01-HQ-8821', style: TextStyle(color: Color(0xFF64748B), fontSize: 12), overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 16),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      '4.9 (1,420 deliveries)',
                                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.grey.shade700),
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
                              const SnackBar(content: Text('Calling courier partner (+91 98765 43210)...'), backgroundColor: Color(0xFF10B981)),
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
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Delivery Verification OTP', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF1E3A8A)), overflow: TextOverflow.ellipsis),
                              SizedBox(height: 2),
                              Text('Share with courier upon receipt', style: TextStyle(color: Color(0xFF3B82F6), fontSize: 11), overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: brandBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text('4892', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: 4)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Back to Home Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/customer'),
                      icon: const Icon(Icons.home_outlined),
                      label: const Text('Back to Customer Home', style: TextStyle(fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F172A),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
