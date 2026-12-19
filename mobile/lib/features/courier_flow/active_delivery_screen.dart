import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:swiftroute/core/location/location_service.dart';
import 'package:swiftroute/core/location/route_service.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/role_controller.dart';
import 'package:swiftroute/features/courier_flow/outbox_sync_controller.dart';
import 'package:swiftroute/widgets/live_delivery_map.dart';

/// Parses GET /api/v1/courier/active-job supporting both the batched `orders` array (up to 5) and single `order`.
List<Map<String, dynamic>> parseActiveJobsResponse(Map<String, dynamic> data) {
  final rawOrders = data['orders'] as List?;
  if (rawOrders != null) {
    return rawOrders.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }
  if (data['order'] != null) {
    return [Map<String, dynamic>.from(data['order'] as Map)];
  }
  return <Map<String, dynamic>>[];
}

class ActiveDeliveryScreen extends ConsumerStatefulWidget {
  const ActiveDeliveryScreen({super.key, this.activeOrderId});

  final String? activeOrderId;

  @override
  ConsumerState<ActiveDeliveryScreen> createState() => _ActiveDeliveryScreenState();
}

class _ActiveDeliveryScreenState extends ConsumerState<ActiveDeliveryScreen> {
  String _workflowStage = 'NAVIGATE_TO_PICKUP'; // NAVIGATE_TO_PICKUP, CONFIRM_PICKUP, IN_TRANSIT, COMPLETE_DELIVERY
  final TextEditingController _otpController = TextEditingController();
  final TextEditingController _dropoffOtpController = TextEditingController();
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isUploadingProof = false;
  String? _proofPath;

  List<Map<String, dynamic>> _activeJobs = [];
  int _selectedJobIndex = 0;

  Map<String, dynamic>? get _activeJobOrder =>
      (_activeJobs.isNotEmpty && _selectedJobIndex < _activeJobs.length)
          ? _activeJobs[_selectedJobIndex]
          : null;

  final LocationService _locationService = LocationService();
  final RouteService _routeService = RouteService();
  LatLng _courierPos = const LatLng(0, 0);
  double _courierHeading = 0.0;
  LatLng _pickupPos = const LatLng(0, 0);
  LatLng _dropoffPos = const LatLng(0, 0);
  List<LatLng> _routePoints = [];
  String _liveEtaText = '';
  DateTime? _lastRouteFetch;

  @override
  void initState() {
    super.initState();
    if (ref.read(authProvider).isAuthenticated) {
      _fetchActiveJob();
    } else {
      _isLoading = false;
    }
  }

  void _selectJob(int index) {
    if (index < 0 || index >= _activeJobs.length) return;
    final orderData = _activeJobs[index];
    final status = (orderData['status'] as String?) ?? 'ASSIGNED';

    String stage = 'NAVIGATE_TO_PICKUP';
    if (status == 'PICKED_UP' || status == 'IN_TRANSIT') {
      stage = 'IN_TRANSIT';
    }

    LatLng pPos = const LatLng(0, 0);
    LatLng dPos = const LatLng(0, 0);
    final pCoords = orderData['pickup_location']?['coordinates'] as List?;
    final dCoords = orderData['dropoff_location']?['coordinates'] as List?;
    if (pCoords != null && pCoords.length >= 2) {
      pPos = LatLng((pCoords[1] as num).toDouble(), (pCoords[0] as num).toDouble());
    }
    if (dCoords != null && dCoords.length >= 2) {
      dPos = LatLng((dCoords[1] as num).toDouble(), (dCoords[0] as num).toDouble());
    }

    setState(() {
      _selectedJobIndex = index;
      _workflowStage = stage;
      _pickupPos = pPos;
      _dropoffPos = dPos;
      _routePoints = [];
      _liveEtaText = '';
      _lastRouteFetch = null;
      _proofPath = null;
      _otpController.clear();
      _dropoffOtpController.clear();
    });
    _refreshRouteForCurrentStage();
  }

  Future<void> _fetchActiveJob() async {
    if (!ref.read(authProvider).isAuthenticated) {
      if (mounted) {
        setState(() {
          _activeJobs = [];
          _selectedJobIndex = 0;
          _isLoading = false;
        });
      }
      return;
    }
    setState(() => _isLoading = true);
    try {
      final dio = ref.read(dioClientProvider).dio;
      final response = await dio.get('/courier/active-job');
      if (response.statusCode == 200 && response.data is Map) {
        final parsed = parseActiveJobsResponse(Map<String, dynamic>.from(response.data as Map));

        if (parsed.isNotEmpty) {
          if (mounted) {
            setState(() {
              _activeJobs = parsed;
              _isLoading = false;
            });
            _selectJob(_selectedJobIndex.clamp(0, parsed.length - 1));
          }
          _startGPSTelemetry();
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _activeJobs = [];
        _selectedJobIndex = 0;
        _isLoading = false;
      });
    }
  }

  Future<void> _refreshRouteForCurrentStage() async {
    final target = (_workflowStage == 'IN_TRANSIT' || _workflowStage == 'COMPLETE_DELIVERY')
        ? _dropoffPos
        : _pickupPos;
    final origin = _courierPos.latitude != 0 ? _courierPos : _pickupPos;
    if (origin.latitude == 0 || target.latitude == 0) return;

    final now = DateTime.now();
    if (_lastRouteFetch != null && now.difference(_lastRouteFetch!).inSeconds < 12) {
      return;
    }
    _lastRouteFetch = now;

    final route = await _routeService.fetchRoadRoute(origin: origin, destination: target);
    if (route != null && route.points.isNotEmpty && mounted) {
      final mins = (route.durationSeconds / 60).round();
      setState(() {
        _routePoints = route.points;
        _liveEtaText = '$mins mins away';
      });
    }
  }

  void _startGPSTelemetry() {
    if (_activeJobs.isEmpty) return;
    final primaryOrderId = _activeJobOrder?['id'] as String? ?? '';
    final vehicleType = _activeJobOrder?['package_type'] as String? ?? '2-Wheeler';
    if (primaryOrderId.isEmpty) return;

    _locationService.startLiveTracking(
      orderId: primaryOrderId,
      onUpdate: (pos, heading) {
        if (!mounted || _activeJobs.isEmpty) return;
        setState(() {
          _courierPos = pos;
          _courierHeading = heading;
        });
        _refreshRouteForCurrentStage();

        final activeIds = _activeJobs
            .map((j) => j['id'] as String? ?? '')
            .where((id) => id.isNotEmpty)
            .toList();

        for (final oid in activeIds) {
          WebSocketManager().sendGPSUpdate(
            orderId: oid,
            lat: pos.latitude,
            lng: pos.longitude,
            heading: heading,
          );
        }
        if (activeIds.isNotEmpty) {
          ref.read(dioClientProvider).dio.post('/courier/telemetry', data: {
            'order_ids': activeIds,
            'vehicle_type': vehicleType,
            'lat': pos.latitude,
            'lng': pos.longitude,
            'heading': heading,
          }).then<void>((_) {}, onError: (_) {});
        }
      },
    );
  }

  void _stopGPSTelemetry() {
    _locationService.stopTracking();
  }

  @override
  void dispose() {
    _stopGPSTelemetry();
    _otpController.dispose();
    _dropoffOtpController.dispose();
    super.dispose();
  }

  Future<void> _verifyPickupOTP() async {
    if (_activeJobOrder == null) return;
    final orderId = _activeJobOrder!['id'] as String;
    final otp = _otpController.text.trim();
    if (otp.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter the Pickup OTP from the sender.'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref.read(dioClientProvider).dio.post('/deliveries/$orderId/pickup/verify', data: {'otp': otp});
      if (!mounted) return;
      setState(() {
        _activeJobs[_selectedJobIndex]['status'] = 'PICKED_UP';
        _workflowStage = 'IN_TRANSIT';
        _isSubmitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pickup OTP verified! Package is now In Transit.'), backgroundColor: Color(0xFF059669)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid Pickup OTP. Please check with the sender.'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _verifyDropoffAndComplete() async {
    if (_activeJobOrder == null) return;
    final orderId = _activeJobOrder!['id'] as String;
    final otp = _dropoffOtpController.text.trim();
    if (otp.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter the Dropoff OTP from the recipient.'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref.read(dioClientProvider).dio.post('/deliveries/$orderId/dropoff/verify', data: {'otp': otp});
      if (!mounted) return;
      final payout = (_activeJobOrder!['courier_payout'] as num?)?.toDouble() ?? 0.0;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Delivery completed! Payout ₹${payout.toStringAsFixed(2)} credited to wallet.'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
      await _fetchActiveJob();
      if (_activeJobs.isEmpty && mounted) {
        context.go('/courier');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid Dropoff OTP. Please verify with recipient.'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _advanceMilestone(String nextStage) async {
    if (!mounted || _activeJobOrder == null) return;
    final orderId = _activeJobOrder!['id'] as String;

    setState(() => _workflowStage = nextStage);

    final payload = {
      "endpoint": '/deliveries/$orderId/events',
      "delivery_id": orderId,
      "event_type": nextStage,
      "timestamp": DateTime.now().toIso8601String(),
    };

    await ref.read(outboxSyncControllerProvider.notifier).queueDeliveryEvent(
          orderId,
          nextStage,
          payload,
        );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Milestone updated to ${nextStage.replaceAll('_', ' ')}'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    }
  }

  void _confirmDeliveryProof() {
    setState(() {
      _isUploadingProof = false;
      _proofPath = 'proof_confirmed_${DateTime.now().millisecondsSinceEpoch}';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Delivery handover proof confirmed.'), backgroundColor: Color(0xFF059669)),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (!next.isAuthenticated) {
        _stopGPSTelemetry();
        if (mounted) {
          setState(() {
            _activeJobs = [];
            _selectedJobIndex = 0;
            _isLoading = false;
          });
        }
        return;
      }
      if (next.role == AppRole.courier &&
          (prev?.userId != next.userId || prev?.role != next.role || prev?.token != next.token)) {
        _fetchActiveJob();
      }
    });

    final p = context.palette;
    final isDark = AppTheme.isDark(context);

    return ColoredBox(
      color: p.canvas,
      child: _isLoading
          ? const SingleChildScrollView(
              child: ResponsivePageContainer(
                padding: EdgeInsets.fromLTRB(AppTheme.spaceMd, AppTheme.spaceMd, AppTheme.spaceMd, 96),
                child: Column(
                  children: [
                    SkeletonCard(height: 150),
                    SkeletonCard(height: 210),
                    SkeletonCard(height: 160),
                  ],
                ),
              ),
            )
          : (_activeJobOrder == null
              ? SingleChildScrollView(
                  child: ResponsivePageContainer(
                    padding: const EdgeInsets.fromLTRB(16, 36, 16, 96),
                    child: EmptyStateCard(
                      icon: Icons.check_circle_outline_rounded,
                      title: 'No Active Delivery',
                      subtitle:
                          'All claimed jobs are complete. Return to the Dispatch Radar to accept new parcels.',
                      actionLabel: 'Return to Courier Radar',
                      actionIcon: Icons.radar_rounded,
                      onAction: () => context.go('/courier'),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: ResponsivePageContainer(
                    padding: const EdgeInsets.fromLTRB(AppTheme.spaceMd, AppTheme.spaceMd, AppTheme.spaceMd, 96),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _activeJobs.length > 1
                                  ? 'Active Batch (${_selectedJobIndex + 1}/${_activeJobs.length})'
                                  : 'Active Delivery Job',
                              style: AppTheme.headingLg.copyWith(color: p.textPrimary),
                            ),
                            IconButton(
                              onPressed: _fetchActiveJob,
                              tooltip: 'Refresh active jobs',
                              icon: Icon(Icons.refresh_rounded, color: p.textPrimary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_activeJobs.length > 1) ...[
                          Text(
                            'SWITCH PARCEL IN BATCH (UP TO 5)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: p.textSecondary,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 50,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _activeJobs.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 8),
                              itemBuilder: (context, idx) {
                                final job = _activeJobs[idx];
                                final isSelected = idx == _selectedJobIndex;
                                final jId = (job['id'] as String?) ?? '';
                                final shortId = jId.length > 6 ? jId.substring(0, 6) : jId;
                                final pkg = (job['package_type'] as String?) ?? 'Parcel';
                                final st = (job['status'] as String?) ?? 'ASSIGNED';
                                final isInTransit = st == 'PICKED_UP' || st == 'IN_TRANSIT';
                                return InkWell(
                                  onTap: () => _selectJob(idx),
                                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: isSelected ? p.heroStart : p.surface,
                                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                                      border: Border.all(
                                        color: isSelected ? p.brandPrimary : p.border,
                                        width: isSelected ? 1.8 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        LivePulseDot(
                                          color: isInTransit ? AppTheme.emeraldLight : p.brandPrimary,
                                          size: 7,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Parcel ${idx + 1} (#$shortId) • $pkg',
                                          style: TextStyle(
                                            color: isSelected ? Colors.white : p.textPrimary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                            // Active Job Header Card
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [p.heroStart, p.heroEnd],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: p.brandPrimary.withValues(alpha: 0.45)),
                                boxShadow: isDark ? const [] : const [AppTheme.elevatedShadow],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Active Job #${(_activeJobOrder!['id'] as String).substring(0, 8)}',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: _workflowStage == 'COMPLETE_DELIVERY' ? AppTheme.successGreen : p.brandPrimary,
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            _workflowStage.replaceAll('_', ' '),
                                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      const Icon(Icons.circle, color: AppTheme.emeraldLight, size: 11),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Pickup: ${(_activeJobOrder!['pickup_address'] as String?)?.isNotEmpty == true ? _activeJobOrder!['pickup_address'] : "Pickup Location"}',
                                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Icon(Icons.location_on_rounded, color: p.brandPrimary, size: 14),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          'Drop-off: ${(_activeJobOrder!['dropoff_address'] as String?)?.isNotEmpty == true ? _activeJobOrder!['dropoff_address'] : "Dropoff Location"}',
                                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Net Payout: ₹${((_activeJobOrder!['courier_payout'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2)}',
                                        style: AppTheme.currencyStyle(fontSize: 15, color: const Color(0xFF34D399)),
                                      ),
                                      if (_liveEtaText.isNotEmpty)
                                        Text(
                                          _liveEtaText,
                                          style: const TextStyle(
                                            color: AppTheme.skyAccent,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                            fontFeatures: [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Live Rider Navigation Map
                            Container(
                              height: 210,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: p.border),
                                boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: LiveDeliveryMap(
                                  courierLocation: _courierPos.latitude != 0 ? _courierPos : _pickupPos,
                                  courierHeading: _courierHeading,
                                  destinationLocation: (_workflowStage == 'IN_TRANSIT' || _workflowStage == 'COMPLETE_DELIVERY')
                                      ? _dropoffPos
                                      : _pickupPos,
                                  routePoints: _routePoints,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Workflow Stage Details Card
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: p.border),
                                boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (_workflowStage == 'NAVIGATE_TO_PICKUP') ...[
                                    Text('Stage 1: Navigate to Pickup Location', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.textPrimary)),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Package: ${(_activeJobOrder!['package_type'] as String?) ?? "Parcel"}\nInstructions: ${(_activeJobOrder!['instructions'] as String?) ?? "Handle carefully"}',
                                      style: TextStyle(color: p.textSecondary, height: 1.4, fontSize: 13),
                                    ),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      height: 48,
                                      child: ElevatedButton.icon(
                                        onPressed: () => _advanceMilestone('CONFIRM_PICKUP'),
                                        icon: const Icon(Icons.pin_drop_rounded),
                                        label: const Text('Arrived at Pickup — Confirm OTP', style: TextStyle(fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: p.brandPrimary,
                                          foregroundColor: p.onBrandPrimary,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                        ),
                                      ),
                                    ),
                                  ] else if (_workflowStage == 'CONFIRM_PICKUP') ...[
                                    Text('Stage 2: Confirm Package Pickup', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.textPrimary)),
                                    const SizedBox(height: 8),
                                    Text('Ask sender for their pickup verification OTP:', style: TextStyle(color: p.textSecondary, fontSize: 13)),
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: _otpController,
                                      keyboardType: TextInputType.number,
                                      style: TextStyle(color: p.textPrimary),
                                      decoration: InputDecoration(
                                        labelText: 'Enter Pickup OTP',
                                        prefixIcon: Icon(Icons.lock_outline, color: p.brandPrimary),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      height: 48,
                                      child: ElevatedButton.icon(
                                        onPressed: _isSubmitting ? null : _verifyPickupOTP,
                                        icon: const Icon(Icons.check_circle_outline_rounded),
                                        label: Text(_isSubmitting ? 'Verifying...' : 'Verify OTP & Start In Transit', style: const TextStyle(fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: p.brandPrimary,
                                          foregroundColor: p.onBrandPrimary,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                        ),
                                      ),
                                    ),
                                  ] else if (_workflowStage == 'IN_TRANSIT') ...[
                                    Text('Stage 3: Package in Transit', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.textPrimary)),
                                    const SizedBox(height: 8),
                                    Text('Streaming live telemetry coordinates to customer map...', style: TextStyle(color: p.textSecondary, height: 1.4, fontSize: 13)),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      height: 48,
                                      child: ElevatedButton.icon(
                                        onPressed: () => _advanceMilestone('COMPLETE_DELIVERY'),
                                        icon: const Icon(Icons.flag_rounded),
                                        label: const Text('Arrived at Destination — Complete', style: TextStyle(fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: p.success,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                        ),
                                      ),
                                    ),
                                  ] else if (_workflowStage == 'COMPLETE_DELIVERY') ...[
                                    Text('Stage 4: Proof of Delivery & Settlement', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.textPrimary)),
                                    const SizedBox(height: 8),
                                    Text('Capture a photograph of the package at destination:', style: TextStyle(color: p.textSecondary, fontSize: 13)),
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: _isUploadingProof ? null : _confirmDeliveryProof,
                                      icon: _isUploadingProof ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.verified_outlined),
                                      label: Text(_proofPath != null ? 'Handover Proof Confirmed ✓' : 'Confirm Handover Proof'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: p.textPrimary,
                                        side: BorderSide(color: p.border),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    TextField(
                                      controller: _dropoffOtpController,
                                      keyboardType: TextInputType.number,
                                      style: TextStyle(color: p.textPrimary),
                                      decoration: InputDecoration(
                                        labelText: 'Enter Recipient Dropoff OTP',
                                        prefixIcon: Icon(Icons.lock_outline, color: p.brandPrimary),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      height: 48,
                                      child: ElevatedButton.icon(
                                        onPressed: (_proofPath == null || _isSubmitting) ? null : _verifyDropoffAndComplete,
                                        icon: const Icon(Icons.check_circle_rounded),
                                        label: Text(_isSubmitting ? 'Settling...' : 'Finalize Delivery & Settle Earnings', style: const TextStyle(fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: p.success,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),

                            // Return to Courier Radar Button
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: OutlinedButton.icon(
                                onPressed: () => context.go('/courier'),
                                icon: const Icon(Icons.radar_rounded),
                                label: const Text('Return to Courier Radar', style: TextStyle(fontWeight: FontWeight.bold)),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: p.textPrimary,
                                  side: BorderSide(color: p.border),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )),
    );
  }
}
