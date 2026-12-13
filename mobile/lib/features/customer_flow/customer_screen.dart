import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/network/dio_client.dart';

final dioProvider = Provider((ref) => DioClient());

class CustomerScreen extends ConsumerStatefulWidget {
  const CustomerScreen({super.key});

  @override
  ConsumerState<CustomerScreen> createState() => _CustomerScreenState();
}

class _CustomerScreenState extends ConsumerState<CustomerScreen> {
  final TextEditingController _pickupController =
      TextEditingController(text: 'Central Hub, M.G. Road, Bangalore');
  final TextEditingController _dropoffController =
      TextEditingController(text: 'Indiranagar 100ft Rd, Bangalore');

  List<double> _pickupCoords = [77.5946, 12.9716];
  List<double> _dropoffCoords = [77.6245, 12.9352];

  int _selectedServiceIndex = 0;
  final double _weightKg = 2.0;
  final String _deliverySpeed = 'Standard';
  bool _isBackendConnected = false;
  bool _isRetrying = false;
  bool _isBooking = false;

  // Authoritative Backend Quote Data
  String? _currentQuoteID;
  double _routeDistanceMeters = 6400.0;
  int _estimatedDurationMins = 18;
  int _totalFarePaise = 0;

  final List<Map<String, dynamic>> _services = [
    {
      'title': '2-Wheeler',
      'subtitle': 'Fast for docs & small items',
      'category': 'Small Parcel',
      'limit': 'Up to 20 kg',
      'eta': '12 mins',
      'icon': Icons.two_wheeler_rounded,
      'color': Color(0xFF2563EB),
    },
    {
      'title': 'Trucks & Tempo',
      'subtitle': 'Heavy goods & commercial',
      'category': 'Medium Box',
      'limit': 'Up to 750 kg',
      'eta': '25 mins',
      'icon': Icons.local_shipping_rounded,
      'color': Color(0xFF059669),
    },
    {
      'title': 'Packers & Movers',
      'subtitle': 'House & office shifting',
      'category': 'Medium Box',
      'limit': 'Full capacity',
      'eta': 'Scheduled',
      'icon': Icons.inventory_2_rounded,
      'color': Color(0xFFD97706),
    },
    {
      'title': 'Express Priority',
      'subtitle': 'Direct instant delivery',
      'category': 'Small Parcel',
      'limit': 'Up to 20 kg',
      'eta': '10 mins',
      'icon': Icons.bolt_rounded,
      'color': Color(0xFFDC2626),
    },
  ];

  @override
  void initState() {
    super.initState();
    _fetchPricingEstimate();
  }

  @override
  void dispose() {
    _pickupController.dispose();
    _dropoffController.dispose();
    super.dispose();
  }

  void _swapAddresses() {
    setState(() {
      final tempText = _pickupController.text;
      _pickupController.text = _dropoffController.text;
      _dropoffController.text = tempText;

      final tempCoords = _pickupCoords;
      _pickupCoords = _dropoffCoords;
      _dropoffCoords = tempCoords;
    });
    _fetchPricingEstimate();
  }

  Future<void> _fetchPricingEstimate() async {
    if (!mounted) return;
    setState(() => _isRetrying = true);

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
        "package_category": category,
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
        _isRetrying = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isBackendConnected = false;
        _isRetrying = false;
      });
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
        "package_type": selectedService['title'],
        "weight_grams": (_weightKg * 1000).toInt(),
        "delivery_speed": speed,
        "instructions": 'Handle carefully',
      });

      if (!mounted) return;

      final orderId = response.data['order']['id'];
      setState(() => _isBooking = false);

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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to dispatch: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  int get _displayFare => _totalFarePaise > 0 ? (_totalFarePaise / 100).round() : 110;

  @override
  Widget build(BuildContext context) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgSoft = Color(0xFFF1F5F9);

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
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Pickup & Dropoff Address Route Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.circle, color: Color(0xFF10B981), size: 14),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('PICKUP FROM', style: TextStyle(color: Color(0xFF64748B), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                                  TextField(
                                    controller: _pickupController,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF0F172A)),
                                    decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 4), border: InputBorder.none),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 16, color: Color(0xFFE2E8F0)),
                        Row(
                          children: [
                            const Icon(Icons.location_on, color: Color(0xFFEF4444), size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('DROP-OFF AT', style: TextStyle(color: Color(0xFF64748B), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                                  TextField(
                                    controller: _dropoffController,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF0F172A)),
                                    decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 4), border: InputBorder.none),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: _swapAddresses,
                              icon: const Icon(Icons.swap_vert_rounded, color: brandBlue),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Porter Rewards Banner Card
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFAF5FF), Color(0xFFEFF6FF)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE0E7FF)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(color: Color(0xFFFEF08A), shape: BoxShape.circle),
                          child: const Icon(Icons.stars_rounded, color: Color(0xFFCA8A04), size: 20),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Explore SwiftRoute Rewards', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF1E1B4B))),
                              SizedBox(height: 2),
                              Text('Earn 2 coins for every ₹100 spent', style: TextStyle(fontSize: 12, color: Color(0xFF475569))),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Announcements Card
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Announcements', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A))),
                      TextButton(onPressed: () {}, child: const Text('View all >', style: TextStyle(color: brandBlue, fontWeight: FontWeight.bold))),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Stack(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(color: const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(12)),
                              child: const Icon(Icons.campaign_rounded, color: brandBlue, size: 22),
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                                child: const Text('2', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Text('Introducing SwiftRoute Enterprise', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF64748B)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Porter Services 2x2 Grid
                  const Text('Choose Service / Fleet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A))),
                  const SizedBox(height: 12),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 1.3,
                    ),
                    itemCount: _services.length,
                    itemBuilder: (context, index) {
                      final item = _services[index];
                      final isSelected = _selectedServiceIndex == index;
                      final color = item['color'] as Color;

                      return GestureDetector(
                        onTap: () {
                          if (!mounted) return;
                          setState(() => _selectedServiceIndex = index);
                          _fetchPricingEstimate();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isSelected ? color.withValues(alpha: 0.08) : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected ? color : const Color(0xFFE2E8F0),
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Icon(item['icon'] as IconData, color: color, size: 28),
                                  if (isSelected)
                                    Icon(Icons.check_circle_rounded, color: color, size: 18),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item['title'] as String, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
                                  const SizedBox(height: 2),
                                  Text(item['subtitle'] as String, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)), overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // Verified Fare & Booking Card with Compact Retry Pill
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _isBackendConnected ? Icons.verified_user_rounded : Icons.wifi_off_rounded,
                                    color: _isBackendConnected ? const Color(0xFF059669) : const Color(0xFFD97706),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      _isBackendConnected ? 'Verified Fare Quote' : 'Live Fare Engine Paused',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: _isBackendConnected ? const Color(0xFF065F46) : const Color(0xFF92400E),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _isBackendConnected
                                    ? '~${(_routeDistanceMeters / 1000).toStringAsFixed(1)} km · $_estimatedDurationMins mins'
                                    : 'Reconnect to fetch server pricing',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                        if (!_isBackendConnected)
                          TextButton.icon(
                            onPressed: _isRetrying ? null : _fetchPricingEstimate,
                            icon: _isRetrying
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFD97706)))
                                : const Icon(Icons.refresh_rounded, size: 16),
                            label: Text(_isRetrying ? 'Syncing...' : 'Retry'),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFF92400E),
                              backgroundColor: const Color(0xFFFEF3C7),
                            ),
                          )
                        else
                          Text('₹$_displayFare', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: brandBlue)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Primary Booking CTA
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: (_isBackendConnected && !_isBooking) ? _bookDelivery : null,
                      icon: _isBooking
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.local_shipping_rounded),
                      label: Text(
                        _isBooking
                            ? 'Dispatching Delivery...'
                            : (_isBackendConnected
                                ? 'Book ${_services[_selectedServiceIndex]['title']} • ₹$_displayFare'
                                : 'Connect Pricing to Book'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brandBlue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 6. PORTER-STYLE BOTTOM LOGISTICS BANNER ASSET (mobile/assets/images/homepage.png)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      alignment: Alignment.bottomLeft,
                      children: [
                        Image.asset(
                          'assets/images/homepage.png',
                          width: double.infinity,
                          height: 200,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              width: double.infinity,
                              height: 180,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: const Center(
                                child: Icon(Icons.location_city_rounded, color: Color(0xFF38BDF8), size: 48),
                              ),
                            );
                          },
                        ),
                        // Subtle Porter Footer Gradient Overlay
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(16, 24, 16, 14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                const Color(0xFF0F172A).withValues(alpha: 0.78),
                              ],
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.shield_outlined, color: Color(0xFF38BDF8), size: 16),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'GPS-tracked fleet across 25+ zones in Bangalore',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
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
        ),
      ),
    );
  }
}
