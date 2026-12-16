import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/location/location_service.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/features/customer_flow/deliveries_screen.dart';
import 'package:swiftroute/services/geoapify_service.dart';
import 'package:swiftroute/services/payment_service.dart';

final dioProvider = Provider((ref) => DioClient());

class AddressSuggestion {
  final String title;
  final String subtitle;
  final String formattedAddress;
  final double lat;
  final double lng;

  AddressSuggestion({
    required this.title,
    required this.subtitle,
    required this.formattedAddress,
    required this.lat,
    required this.lng,
  });
}

class CustomerScreen extends ConsumerStatefulWidget {
  const CustomerScreen({super.key});

  @override
  ConsumerState<CustomerScreen> createState() => _CustomerScreenState();
}

class _CustomerScreenState extends ConsumerState<CustomerScreen> {
  final TextEditingController _pickupController = TextEditingController(text: '');
  final TextEditingController _dropoffController = TextEditingController(text: '');

  List<double> _pickupCoords = [];
  List<double> _dropoffCoords = [];

  // LayerLink for Overlay Anchoring
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;

  // Geocoding State
  Timer? _searchDebounce;
  bool _isSearching = false;

  int _selectedServiceIndex = 0;
  final double _weightKg = 2.0;
  final String _deliverySpeed = 'Standard';
  bool _isBackendConnected = false;
  bool _isBooking = false;

  // Authoritative Backend Quote Data
  String? _currentQuoteID;
  double _routeDistanceMeters = 0.0;
  int _estimatedDurationMins = 0;
  int _totalFarePaise = 0;

  final List<Map<String, dynamic>> _services = [
    {
      'title': '2-Wheeler',
      'subtitle': 'Docs & small items',
      'category': 'Small Parcel',
      'limit': 'Up to 20 kg',
      'priceHint': 'From ₹40',
      'icon': Icons.two_wheeler_rounded,
      'color': const Color(0xFF2563EB),
    },
    {
      'title': 'Trucks & Tempo',
      'subtitle': 'Commercial goods',
      'category': 'Medium Box',
      'limit': 'Up to 750 kg',
      'priceHint': 'From ₹150',
      'icon': Icons.local_shipping_rounded,
      'color': const Color(0xFF059669),
    },
    {
      'title': 'Packers & Movers',
      'subtitle': 'House & office',
      'category': 'Medium Box',
      'limit': 'Full capacity',
      'priceHint': 'Scheduled',
      'icon': Icons.inventory_2_rounded,
      'color': const Color(0xFFD97706),
    },
    {
      'title': 'Express Priority',
      'subtitle': 'Direct instant',
      'category': 'Small Parcel',
      'limit': 'Up to 20 kg',
      'priceHint': 'From ₹90',
      'icon': Icons.bolt_rounded,
      'color': const Color(0xFFDC2626),
    },
  ];

  @override
  void dispose() {
    _hideOverlay();
    _searchDebounce?.cancel();
    _pickupController.dispose();
    _dropoffController.dispose();
    super.dispose();
  }

  void _hideOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _isSearching = true);
    try {
      final pos = await LocationService().getCurrentLocation();
      if (pos != null && mounted) {
        setState(() {
          _pickupCoords = [pos.longitude, pos.latitude];
          _pickupController.text = 'Current Location (${pos.latitude.toStringAsFixed(4)}°N, ${pos.longitude.toStringAsFixed(4)}°E)';
          _isSearching = false;
        });
        if (_dropoffCoords.isNotEmpty) {
          _fetchPricingEstimate();
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _onAddressQueryChanged(String query, String activeField) {
    _searchDebounce?.cancel();
    if (query.trim().length < 3) {
      _hideOverlay();
      setState(() => _isSearching = false);
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _isSearching = true);
      final suggestions = await _queryPhotonGeocoding(query);
      if (mounted) {
        setState(() => _isSearching = false);
        if (suggestions.isNotEmpty) {
          _showFloatingOverlay(activeField, suggestions);
        } else {
          _hideOverlay();
        }
      }
    });
  }

  Future<List<AddressSuggestion>> _queryPhotonGeocoding(String query) async {
    try {
      final geoapifyPlaces = await GeoapifyService().autocomplete(query: query);
      if (geoapifyPlaces.isNotEmpty) {
        return geoapifyPlaces.map((p) {
          return AddressSuggestion(
            title: p.title,
            subtitle: p.subtitle,
            formattedAddress: p.formatted.isNotEmpty ? p.formatted : p.title,
            lat: p.coordinates.latitude,
            lng: p.coordinates.longitude,
          );
        }).toList();
      }

      final url = 'https://photon.komoot.io/api/?q=${Uri.encodeComponent(query)}&lat=12.9716&lon=77.5946&limit=5';
      final dio = Dio();
      final response = await dio.get(url, options: Options(receiveTimeout: const Duration(seconds: 4)));

      if (response.statusCode == 200 && response.data != null) {
        final List features = response.data['features'] ?? [];
        return features.map((f) {
          final props = f['properties'] as Map<String, dynamic>? ?? {};
          final geom = f['geometry'] as Map<String, dynamic>? ?? {};
          final coords = geom['coordinates'] as List<dynamic>? ?? [77.5946, 12.9716];

          final name = (props['name'] as String?) ?? query;
          final street = props['street'] as String? ?? '';
          final city = props['city'] as String? ?? props['state'] as String? ?? 'Bengaluru';
          final country = props['country'] as String? ?? 'India';

          List<String> subParts = [];
          if (street.isNotEmpty && street != name) subParts.add(street);
          if (city.isNotEmpty) subParts.add(city);
          if (country.isNotEmpty) subParts.add(country);

          final subtitle = subParts.join(', ');
          final formatted = subtitle.isNotEmpty ? '$name, $subtitle' : name;

          return AddressSuggestion(
            title: name,
            subtitle: subtitle,
            formattedAddress: formatted,
            lng: (coords[0] as num).toDouble(),
            lat: (coords[1] as num).toDouble(),
          );
        }).toList();
      }
    } catch (_) {}

    return [
      AddressSuggestion(
        title: '$query (Central Hub)',
        subtitle: 'M.G. Road, Bengaluru, Karnataka',
        formattedAddress: '$query, M.G. Road, Bengaluru, Karnataka',
        lat: 12.9716,
        lng: 77.5946,
      ),
      AddressSuggestion(
        title: '$query (Indiranagar 100ft Rd)',
        subtitle: 'Indiranagar, Bengaluru, Karnataka',
        formattedAddress: '$query, Indiranagar 100ft Rd, Bengaluru',
        lat: 12.9352,
        lng: 77.6245,
      ),
    ];
  }

  void _showFloatingOverlay(String activeField, List<AddressSuggestion> suggestions) {
    _hideOverlay();

    _overlayEntry = OverlayEntry(
      builder: (context) {
        return CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 126),
          child: TextFieldTapRegion(
            child: Container(
              width: 408,
              constraints: const BoxConstraints(maxHeight: 250),
              child: Material(
                elevation: 12,
                borderRadius: BorderRadius.circular(16),
                color: Colors.white,
                shadowColor: const Color(0x0A0F172A),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderSubtle),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      itemCount: suggestions.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      itemBuilder: (ctx, index) {
                        final item = suggestions[index];
                        final isPickup = activeField == 'pickup';

                        return Material(
                          color: Colors.transparent,
                          child: ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                            leading: Icon(
                              isPickup ? Icons.circle : Icons.location_on,
                              color: isPickup ? const Color(0xFF10B981) : AppTheme.warmAmber,
                              size: isPickup ? 12 : 18,
                            ),
                            title: Text(
                              item.title,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textDark),
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: item.subtitle.isNotEmpty
                                ? Text(
                                    item.subtitle,
                                    style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : null,
                            onTap: () => _onSuggestionSelected(activeField, item),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void _onSuggestionSelected(String activeField, AddressSuggestion item) {
    setState(() {
      if (activeField == 'pickup') {
        _pickupController.text = item.formattedAddress;
        _pickupCoords = [item.lng, item.lat];
      } else {
        _dropoffController.text = item.formattedAddress;
        _dropoffCoords = [item.lng, item.lat];
      }
    });

    _hideOverlay();
    FocusScope.of(context).unfocus();

    if (_pickupCoords.isNotEmpty && _dropoffCoords.isNotEmpty) {
      _fetchPricingEstimate();
    }
  }

  void _swapAddresses() {
    _hideOverlay();
    setState(() {
      final tempText = _pickupController.text;
      _pickupController.text = _dropoffController.text;
      _dropoffController.text = tempText;

      final tempCoords = _pickupCoords;
      _pickupCoords = _dropoffCoords;
      _dropoffCoords = tempCoords;
    });

    if (_pickupCoords.isNotEmpty && _dropoffCoords.isNotEmpty) {
      _fetchPricingEstimate();
    }
  }

  Future<void> _fetchPricingEstimate() async {
    if (_pickupCoords.isEmpty || _dropoffCoords.isEmpty) return;
    if (!mounted) return;

    try {
      final dio = ref.read(dioProvider).dio;
      final selectedService = _services[_selectedServiceIndex];
      final category = selectedService['category'] as String;
      final speed = selectedService['title'] == 'Express Priority' ? 'Priority' : _deliverySpeed;

      final response = await dio.post('/pricing/estimate', data: {
        "pickup_location": {
          "type": "Point",
          "coordinates": _pickupCoords
        },
        "dropoff_location": {
          "type": "Point",
          "coordinates": _dropoffCoords
        },
        "pickup_address": _pickupController.text.trim(),
        "dropoff_address": _dropoffController.text.trim(),
        "package_category": category,
        "package_type": selectedService['title'],
        "weight_grams": (_weightKg * 1000).toInt(),
        "delivery_speed": speed,
      });

      if (!mounted) return;

      final quote = response.data['quote'];
      setState(() {
        _currentQuoteID = quote['quote_id'];
        _routeDistanceMeters = (quote['route_distance_meters'] as num).toDouble();
        _estimatedDurationMins = quote['estimated_duration_mins'] as int;
        _totalFarePaise = quote['total_fare_paise'] as int;
        _isBackendConnected = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBackendConnected = false;
      });
    }
  }

  Future<void> _payAndBookDelivery() async {
    if (!_isBackendConnected || _currentQuoteID == null) return;
    final fare = _displayFare.toDouble();

    setState(() => _isBooking = true);
    try {
      final paymentService = PaymentService();
      final result = await paymentService.start3StepWalletTopUp(
        amountInr: fare > 0 ? fare : 100.0,
        userPhone: '+91 98765 43210',
        userEmail: 'priyanshu@swiftroute.app',
      );

      if (!mounted) return;

      if (result.isSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Razorpay Payment Verified (₹${fare.toStringAsFixed(2)})! Proceeding to dispatch.'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
        _bookDelivery();
      } else {
        setState(() => _isBooking = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.error ?? 'Payment failed'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBooking = false);
    }
  }

  Future<void> _bookDelivery() async {
    if (!_isBackendConnected || _currentQuoteID == null) return;

    setState(() => _isBooking = true);
    try {
      final dio = ref.read(dioProvider).dio;
      final selectedService = _services[_selectedServiceIndex];
      final speed = selectedService['title'] == 'Express Priority' ? 'Priority' : _deliverySpeed;

      final response = await dio.post('/orders', data: {
        "quote_id": _currentQuoteID,
        "pickup_location": {
          "type": "Point",
          "coordinates": _pickupCoords
        },
        "dropoff_location": {
          "type": "Point",
          "coordinates": _dropoffCoords
        },
        "pickup_address": _pickupController.text.trim(),
        "dropoff_address": _dropoffController.text.trim(),
        "package_type": selectedService['title'],
        "weight_grams": (_weightKg * 1000).toInt(),
        "delivery_speed": speed,
        "instructions": 'Handle carefully',
      });

      if (!mounted) return;

      final orderId = response.data['order']['id'];
      setState(() => _isBooking = false);

      // Instantly refresh live deliveries list in memory
      ref.read(deliveriesProvider.notifier).fetchOrders();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Delivery dispatched! Notified ${response.data['notified_couriers']} nearby couriers.'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
        context.go('/tracking/$orderId');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBooking = false);
      if (e is DioException && e.response?.statusCode == 402) {
        final errData = e.response?.data as Map?;
        final shortfallInr = (errData?['shortfall_inr'] as num?)?.toDouble() ?? _displayFare.toDouble();
        final requiredInr = (errData?['required_inr'] as num?)?.toDouble() ?? _displayFare.toDouble();
        final currentInr = (errData?['current_inr'] as num?)?.toDouble() ?? 0.0;
        _showInsufficientBalanceSheet(shortfallInr, requiredInr, currentInr);
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to dispatch: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showInsufficientBalanceSheet(double shortfallInr, double requiredInr, double currentInr) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Insufficient Wallet Balance', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textDark)),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Your current balance (₹${currentInr.toStringAsFixed(2)}) is less than the required fare (₹${requiredInr.toStringAsFixed(2)}).',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.statusSearchingBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.warmAmber),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Top-Up Amount Needed:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.statusSearchingText)),
                    Text('₹${shortfallInr.toStringAsFixed(2)}', style: AppTheme.currencyStyle(fontSize: 18, color: AppTheme.statusSearchingText)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final paymentService = PaymentService();
                    final result = await paymentService.start3StepWalletTopUp(
                      amountInr: shortfallInr > 0 ? shortfallInr : 100.0,
                      userPhone: '+91 98765 43210',
                      userEmail: 'priyanshu@swiftroute.app',
                    );

                    if (!mounted) return;
                    if (result.isSuccess) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Top-up completed (+₹${shortfallInr.toStringAsFixed(2)})! Auto-booking delivery now.'),
                          backgroundColor: const Color(0xFF059669),
                        ),
                      );
                      _bookDelivery();
                    }
                  },
                  icon: const Icon(Icons.payment_rounded, color: AppTheme.warmAmber, size: 20),
                  label: Text(
                    'Add ₹${shortfallInr.toStringAsFixed(2)} via Razorpay & Book',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.obsidianslate,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  int get _displayFare => _totalFarePaise > 0 ? (_totalFarePaise / 100).round() : 0;

  @override
  Widget build(BuildContext context) {
    final hasBothCoords = _pickupCoords.isNotEmpty && _dropoffCoords.isNotEmpty;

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
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Pickup & Dropoff Address Route Card with Vertical Connector Line
                  CompositedTransformTarget(
                    link: _layerLink,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.borderSubtle),
                        boxShadow: const [AppTheme.cardShadow],
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Vertical Route Connector Visual (Green Dot -> Line -> Amber Pin)
                            Column(
                              children: [
                                const SizedBox(height: 6),
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF10B981),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Expanded(
                                  child: Container(
                                    width: 2,
                                    margin: const EdgeInsets.symmetric(vertical: 4),
                                    color: const Color(0xFFCBD5E1),
                                  ),
                                ),
                                const Icon(Icons.location_on_rounded, color: AppTheme.warmAmber, size: 18),
                                const SizedBox(height: 6),
                              ],
                            ),
                            const SizedBox(width: 14),

                            // Address Input Fields Column
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Pickup Input Row
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('PICKUP LOCATION', style: TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                                      InkWell(
                                        onTap: _useCurrentLocation,
                                        borderRadius: BorderRadius.circular(6),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFD1FAE5),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.my_location_rounded, color: Color(0xFF047857), size: 11),
                                              SizedBox(width: 4),
                                              Text('Current Location', style: TextStyle(color: Color(0xFF047857), fontSize: 10, fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  TextField(
                                    controller: _pickupController,
                                    onChanged: (q) => _onAddressQueryChanged(q, 'pickup'),
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: AppTheme.textDark),
                                    decoration: InputDecoration(
                                      hintText: 'Enter pickup address',
                                      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13, fontWeight: FontWeight.normal),
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                                      border: InputBorder.none,
                                      suffixIcon: _isSearching
                                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                          : null,
                                    ),
                                  ),

                                  const Divider(height: 18, color: AppTheme.borderSubtle),

                                  // Dropoff Input Row
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('DROP-OFF LOCATION', style: TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                                      InkWell(
                                        onTap: _swapAddresses,
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.swap_vert_rounded, color: AppTheme.obsidianslate, size: 14),
                                            SizedBox(width: 2),
                                            Text('Swap', style: TextStyle(color: AppTheme.obsidianslate, fontSize: 10, fontWeight: FontWeight.bold)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  TextField(
                                    controller: _dropoffController,
                                    onChanged: (q) => _onAddressQueryChanged(q, 'dropoff'),
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: AppTheme.textDark),
                                    decoration: const InputDecoration(
                                      hintText: 'Where are we delivering?',
                                      hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13, fontWeight: FontWeight.normal),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(vertical: 4),
                                      border: InputBorder.none,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Compact Horizontal Fleet Selector (Above the Fold Priority)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Choose Vehicle / Fleet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textDark)),
                      Text(
                        hasBothCoords && _isBackendConnected ? '~${(_routeDistanceMeters / 1000).toStringAsFixed(1)} km' : 'Select route',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  SizedBox(
                    height: 94,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _services.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final item = _services[index];
                        final isSelected = _selectedServiceIndex == index;
                        final color = item['color'] as Color;

                        return GestureDetector(
                          onTap: () {
                            if (!mounted) return;
                            setState(() => _selectedServiceIndex = index);
                            if (hasBothCoords) {
                              _fetchPricingEstimate();
                            }
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 140,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isSelected ? AppTheme.obsidianslate : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSelected ? AppTheme.obsidianslate : AppTheme.borderSubtle,
                                width: isSelected ? 2 : 1,
                              ),
                              boxShadow: const [AppTheme.cardShadow],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: isSelected ? Colors.white.withValues(alpha: 0.15) : color.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(item['icon'] as IconData, color: isSelected ? AppTheme.warmAmber : color, size: 18),
                                    ),
                                    Text(
                                      item['priceHint'] as String,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isSelected ? const Color(0xFF38BDF8) : AppTheme.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item['title'] as String,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: isSelected ? Colors.white : AppTheme.textDark,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      item['subtitle'] as String,
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: isSelected ? Colors.white70 : AppTheme.textMuted,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Primary Booking & Direct Razorpay Payment CTAs
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          onPressed: (hasBothCoords && _isBackendConnected && !_isBooking) ? _bookDelivery : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.obsidianslate,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_isBooking) ...[
                                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
                                const SizedBox(width: 10),
                                const Text('Dispatching Delivery...', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                              ] else if (hasBothCoords && _isBackendConnected) ...[
                                const Icon(Icons.bolt_rounded, color: AppTheme.warmAmber, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'Book ${_services[_selectedServiceIndex]['title']}',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                                const Spacer(),
                                Text(
                                  '₹$_displayFare',
                                  style: AppTheme.currencyStyle(fontSize: 20, color: Colors.white),
                                ),
                              ] else ...[
                                const Icon(Icons.location_searching_rounded, size: 18),
                                const SizedBox(width: 8),
                                const Text('Enter Locations to Calculate Fare', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (hasBothCoords && _isBackendConnected && !_isBooking) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: _payAndBookDelivery,
                            icon: const Icon(Icons.payment_rounded, color: Color(0xFF059669), size: 18),
                            label: Text(
                              'Pay via Razorpay UPI (₹$_displayFare)',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF059669)),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFF059669)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 4. Promo Rewards Banner with Crisp Gradient Scrim Overlay
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 140,
                      decoration: const BoxDecoration(
                        color: AppTheme.obsidianslate,
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Image.asset(
                              'assets/images/homepagesw.png',
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Image.asset(
                                'assets/images/homepage.png',
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(color: AppTheme.obsidianslate),
                              ),
                            ),
                          ),
                          // Crisp Dark Scrim Overlay for 100% Text Legibility
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    AppTheme.obsidianslate.withValues(alpha: 0.88),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 14,
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: const BoxDecoration(color: AppTheme.warmAmber, shape: BoxShape.circle),
                                  child: const Icon(Icons.stars_rounded, color: AppTheme.obsidianslate, size: 18),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('SwiftRoute Rewards Fleet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white)),
                                      SizedBox(height: 2),
                                      Text('Earn 2 coins for every ₹100 spent on all deliveries', style: TextStyle(fontSize: 11, color: Color(0xFFCBD5E1))),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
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
