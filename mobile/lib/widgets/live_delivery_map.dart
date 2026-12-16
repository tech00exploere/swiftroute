import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class LiveDeliveryMap extends StatefulWidget {
  final LatLng courierLocation;
  final double courierHeading;
  final LatLng destinationLocation;
  final List<LatLng> routePoints;
  final MapController? mapController;

  const LiveDeliveryMap({
    super.key,
    required this.courierLocation,
    this.courierHeading = 0.0,
    required this.destinationLocation,
    this.routePoints = const [],
    this.mapController,
  });

  @override
  State<LiveDeliveryMap> createState() => _LiveDeliveryMapState();
}

class _LiveDeliveryMapState extends State<LiveDeliveryMap> with SingleTickerProviderStateMixin {
  late final MapController _internalController;
  late final AnimationController _animController;
  late LatLng _fromPos;
  late LatLng _toPos;
  late double _fromHeading;
  late double _toHeading;
  bool _autoFollow = true;

  MapController get _controller => widget.mapController ?? _internalController;

  @override
  void initState() {
    super.initState();
    _internalController = MapController();
    _fromPos = widget.courierLocation;
    _toPos = widget.courierLocation;
    _fromHeading = widget.courierHeading;
    _toHeading = widget.courierHeading;

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void didUpdateWidget(covariant LiveDeliveryMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final posChanged = oldWidget.courierLocation != widget.courierLocation;
    final headingChanged = (oldWidget.courierHeading - widget.courierHeading).abs() > 0.5;

    if (posChanged || headingChanged) {
      _fromPos = _interpolatedPos;
      _toPos = widget.courierLocation;
      _fromHeading = _interpolatedHeading;
      _toHeading = widget.courierHeading;

      // Avoid animating from (0,0) when the first real GPS coordinate arrives
      if (_fromPos.latitude == 0 && _fromPos.longitude == 0) {
        _fromPos = _toPos;
      }

      _animController.forward(from: 0);

      if (_autoFollow && _toPos.latitude != 0 && _toPos.longitude != 0) {
        try {
          _controller.move(_toPos, _controller.camera.zoom);
        } catch (_) {}
      }
    }
  }

  LatLng get _interpolatedPos {
    final t = Curves.easeOutCubic.transform(_animController.value);
    return LatLng(
      _fromPos.latitude + (_toPos.latitude - _fromPos.latitude) * t,
      _fromPos.longitude + (_toPos.longitude - _fromPos.longitude) * t,
    );
  }

  double get _interpolatedHeading {
    final t = Curves.easeOutCubic.transform(_animController.value);
    double diff = (_toHeading - _fromHeading) % 360;
    if (diff > 180) diff -= 360;
    if (diff < -180) diff += 360;
    return _fromHeading + diff * t;
  }

  @override
  void dispose() {
    _animController.dispose();
    if (widget.mapController == null) {
      _internalController.dispose();
    }
    super.dispose();
  }

  void _recenterMap() {
    setState(() => _autoFollow = true);
    final target = _toPos.latitude != 0
        ? _toPos
        : (widget.destinationLocation.latitude != 0
            ? widget.destinationLocation
            : const LatLng(28.6692, 77.4538));
    try {
      _controller.move(target, 15.0);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final currentCourier = _interpolatedPos;
    final hasCourierLoc = currentCourier.latitude != 0 && currentCourier.longitude != 0;
    final hasDestLoc = widget.destinationLocation.latitude != 0 && widget.destinationLocation.longitude != 0;

    final effectivePoints = widget.routePoints.isNotEmpty
        ? widget.routePoints
        : [
            if (hasCourierLoc) currentCourier,
            if (hasDestLoc) widget.destinationLocation,
          ];

    final initialCenter = hasCourierLoc
        ? currentCourier
        : (hasDestLoc ? widget.destinationLocation : const LatLng(28.6692, 77.4538));

    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: 14.5,
            onPositionChanged: (camera, hasGesture) {
              if (hasGesture && _autoFollow) {
                setState(() => _autoFollow = false);
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.swiftroute.app',
            ),
            if (effectivePoints.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: effectivePoints,
                    strokeWidth: 7.0,
                    color: const Color(0xFF1D4ED8).withValues(alpha: 0.3),
                  ),
                  Polyline(
                    points: effectivePoints,
                    strokeWidth: 3.5,
                    color: const Color(0xFF1D4ED8),
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (hasCourierLoc)
                  Marker(
                    point: currentCourier,
                    width: 44,
                    height: 44,
                    child: Transform.rotate(
                      angle: _interpolatedHeading * math.pi / 180.0,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: Color(0xFF1D4ED8),
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 8)],
                        ),
                        child: const Icon(
                          Icons.navigation,
                          color: Color(0xFFF59E0B),
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                if (hasDestLoc)
                  Marker(
                    point: widget.destinationLocation,
                    width: 44,
                    height: 44,
                    child: const Icon(
                      Icons.location_on,
                      color: Color(0xFF10B981),
                      size: 38,
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: FloatingActionButton.small(
            heroTag: 'recenter_map_btn',
            backgroundColor: Colors.white,
            foregroundColor: _autoFollow ? const Color(0xFF1D4ED8) : const Color(0xFF0F172A),
            onPressed: _recenterMap,
            tooltip: 'Recenter on Courier',
            child: Icon(_autoFollow ? Icons.my_location_rounded : Icons.location_searching_rounded),
          ),
        ),
      ],
    );
  }
}
