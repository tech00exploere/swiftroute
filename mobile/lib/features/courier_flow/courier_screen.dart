import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/database/database.dart';
import 'package:swiftroute/features/courier_flow/outbox_sync_controller.dart';

class CourierScreen extends ConsumerStatefulWidget {
  const CourierScreen({super.key});

  @override
  ConsumerState<CourierScreen> createState() => _CourierScreenState();
}

class _CourierScreenState extends ConsumerState<CourierScreen> {
  bool _isOnline = false;
  bool _simulateOffline = false;
  bool _hasIncomingOrder = true;
  int _countdown = 15;
  Timer? _timer;
  String? _acceptedOrderID;
  String _workflowStage = 'NAVIGATE_TO_PICKUP';

  int _selectedDayFilterIndex = 0; // 0: Today, 1: Yesterday, 2: 11 Dec, 3: 10 Dec

  final List<Map<String, dynamic>> _dailyPerformanceLogs = [
    {
      'date': 'Today',
      'fullDate': 'Dec 13, 2026',
      'hoursWorked': '6.5 hrs',
      'earnings': '₹850.50',
      'completed': '6',
      'rating': '4.9 ★',
      'acceptance': '98%',
      'intensity': 0.8, // 80% intensity -> Darker Amber
      'tasks': [
        {
          'id': '650123456789',
          'route': 'Central Hub, M.G. Rd ➔ Indiranagar 100ft Rd',
          'time': '6:45 PM',
          'payout': '₹110.50',
          'status': 'DELIVERED',
        },
        {
          'id': '650198765432',
          'route': 'Koramangala 5th Block ➔ HSR Layout Sec 2',
          'time': '4:15 PM',
          'payout': '₹145.00',
          'status': 'DELIVERED',
        },
        {
          'id': '650111223344',
          'route': 'Whitefield Main Rd ➔ Marathahalli Bridge',
          'time': '1:30 PM',
          'payout': '₹220.00',
          'status': 'DELIVERED',
        },
      ],
    },
    {
      'date': 'Yesterday',
      'fullDate': 'Dec 12, 2026',
      'hoursWorked': '8.2 hrs',
      'earnings': '₹1,240.00',
      'completed': '9',
      'rating': '5.0 ★',
      'acceptance': '100%',
      'intensity': 1.0, // 100% max intensity -> Deep Amber
      'tasks': [
        {
          'id': '650188776655',
          'route': 'MG Road ➔ Electronic City Phase 1',
          'time': '7:15 PM',
          'payout': '₹310.00',
          'status': 'DELIVERED',
        },
        {
          'id': '650144332211',
          'route': 'Jayanagar 4th Block ➔ BTM Layout 2nd Stage',
          'time': '3:40 PM',
          'payout': '₹125.00',
          'status': 'DELIVERED',
        },
      ],
    },
    {
      'date': '11 Dec',
      'fullDate': 'Dec 11, 2026',
      'hoursWorked': '0 hrs (Day Off)',
      'earnings': '₹0.00',
      'completed': '0',
      'rating': '—',
      'acceptance': '—',
      'intensity': 0.0, // 0% intensity -> Black/Dark Slate
      'tasks': [],
    },
    {
      'date': '10 Dec',
      'fullDate': 'Dec 10, 2026',
      'hoursWorked': '4.0 hrs',
      'earnings': '₹620.00',
      'completed': '4',
      'rating': '4.8 ★',
      'acceptance': '95%',
      'intensity': 0.45, // 45% intensity -> Moderate Amber
      'tasks': [
        {
          'id': '650133221100',
          'route': 'Banashankari 3rd Stage ➔ JP Nagar 6th Phase',
          'time': '5:10 PM',
          'payout': '₹155.00',
          'status': 'DELIVERED',
        },
      ],
    },
  ];

  final TextEditingController _otpController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _countdown = 15;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_countdown > 0 && _isOnline) {
        setState(() => _countdown--);
      } else if (!_isOnline) {
        // paused
      } else {
        timer.cancel();
        setState(() => _hasIncomingOrder = false);
      }
    });
  }

  Future<void> _claimOrder(String orderId) async {
    try {
      final dio = ref.read(dioClientProvider).dio;
      final response = await dio.post('/orders/$orderId/claim', data: {
        "courier_id": "650999999999999999999999"
      });

      if (!mounted) return;

      setState(() {
        _acceptedOrderID = response.data['order']['id'];
        _hasIncomingOrder = false;
        _workflowStage = 'NAVIGATE_TO_PICKUP';
      });
      _timer?.cancel();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Delivery accepted successfully. Navigating to pickup.'), backgroundColor: Color(0xFF059669)),
        );
        context.go('/courier/active');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _hasIncomingOrder = false);
      _timer?.cancel();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This delivery has already been accepted by another partner.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  Color _getPillColor(double intensity, bool isSelected) {
    if (intensity == 0.0) {
      return isSelected ? const Color(0xFF334155) : const Color(0xFF0F172A);
    }
    // Scale intensity: darker amber for more hours worked
    if (intensity >= 0.8) {
      return const Color(0xFFD97706); // Dark Amber
    } else if (intensity >= 0.4) {
      return const Color(0xFFF59E0B); // Amber/Yellow
    }
    return const Color(0xFFFBBF24); // Light Amber
  }

  @override
  Widget build(BuildContext context) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgSoft = Color(0xFFF1F5F9);
    final activePerf = _dailyPerformanceLogs[_selectedDayFilterIndex];
    final List tasks = activePerf['tasks'] as List;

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
              title: const Text('Courier Dispatch Radar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF0F172A))),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Offline Banner
                  if (_simulateOffline)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade100,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.orange.shade400),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.cloud_off, color: Colors.orange, size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Airplane Mode Simulated · Outbox queue active',
                              style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // 1. Courier Header Dashboard Card with Dynamic Work Intensity Heatmap
                  Container(
                    padding: const EdgeInsets.all(20),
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
                            const Text('Courier Partner', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.bold)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(color: const Color(0xFF059669), borderRadius: BorderRadius.circular(10)),
                              child: const Text('Verified Partner', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _isOnline ? "You're Online" : "You're Offline",
                          style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isOnline ? "Stay available to receive nearby dispatch offers." : "Go online when you're ready to receive deliveries.",
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                        ),
                        const SizedBox(height: 16),
                        const Divider(height: 1, color: Colors.white12),
                        const SizedBox(height: 14),

                        // Dynamic Work Intensity Heatmap Pills (Darker Yellow = More Worked, Black = No Work)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Work Log History:', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold)),
                            Row(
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
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Selected Day Header & Hours Worked
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${activePerf['fullDate']} Performance', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                              child: Text('${activePerf['hoursWorked']}', style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Stats Row for Selected Day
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

                  // 2. Tasks Completed on Selected Day Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Tasks Completed on ${activePerf['date']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(8)),
                              child: Text('${tasks.length} Jobs', style: const TextStyle(color: Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (tasks.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16.0),
                            child: Center(
                              child: Text('No delivery tasks completed on this day (Day Off).', style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                            ),
                          )
                        else
                          ...tasks.map((task) => Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle_outline, color: Color(0xFF059669), size: 20),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('#${task['id']} · ${task['time']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A))),
                                          const SizedBox(height: 2),
                                          Text(task['route'] as String, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)), overflow: TextOverflow.ellipsis),
                                        ],
                                      ),
                                    ),
                                    Text(task['payout'] as String, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF059669))),
                                  ],
                                ),
                              )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. Availability & Offline Simulation Controls Card
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        SwitchListTile(
                          title: const Text('Online Availability', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                          subtitle: Text(_isOnline ? 'GPS Active · Searching 5km radius' : 'Dispatches are currently paused', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          value: _isOnline,
                          activeThumbColor: brandBlue,
                          onChanged: (val) => setState(() {
                            _isOnline = val;
                            if (val) _startCountdown();
                          }),
                        ),
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        SwitchListTile(
                          title: const Text('Simulate Airplane Mode', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.orange)),
                          subtitle: const Text('Queues delivery milestones in Drift SQLite Outbox', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          value: _simulateOffline,
                          activeThumbColor: Colors.orange,
                          onChanged: (val) => setState(() => _simulateOffline = val),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 4. Dispatch Radar Offer / Offline Banner
                  if (!_isOnline) ...[
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.radar, size: 48, color: Color(0xFF94A3B8)),
                          SizedBox(height: 12),
                          Text("You're Offline", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                          SizedBox(height: 4),
                          Text("Turn on Availability above to receive nearby delivery dispatches.", textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                        ],
                      ),
                    ),
                  ] else if (_hasIncomingOrder && _acceptedOrderID == null) ...[
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF7ED),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFFDBA74), width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.orange.withValues(alpha: 0.1),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.bolt_rounded, color: Colors.orange, size: 20),
                                  SizedBox(width: 6),
                                  Text('Incoming Dispatch Offer', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFFC2410C))),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _countdown < 5 ? Colors.red.shade100 : Colors.orange.shade200,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text('Expires in ${_countdown}s', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.black87)),
                              ),
                            ],
                          ),
                          const Divider(height: 20, color: Color(0xFFFED7AA)),
                          const Text('📍 Pickup: Central Hub, M.G. Road (1.2 km away)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF0F172A))),
                          const SizedBox(height: 6),
                          const Text('🏁 Dropoff: Indiranagar 100ft Rd (3.4 km)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF0F172A))),
                          const SizedBox(height: 6),
                          const Text('📦 Package: 2-Wheeler · Small Parcel · Fragile', style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                          const SizedBox(height: 14),
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Courier Net Payout (85%)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                              Text('₹110.50', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () {
                                    if (!mounted) return;
                                    setState(() => _hasIncomingOrder = false);
                                  },
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                    side: const BorderSide(color: Colors.red),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: const Text('Decline', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () => _claimOrder('650123456789012345678901'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: const Text('Accept Delivery', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.radar, size: 48, color: brandBlue),
                          SizedBox(height: 12),
                          Text("Searching for Deliveries...", textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                          SizedBox(height: 4),
                          Text('Location active · Connected to dispatch engine', style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),

                  // 5. Drift SQLite Sync Outbox Inspector Card
                  FutureBuilder<List<SyncOutboxData>>(
                    future: ref.read(outboxSyncControllerProvider.notifier).pendingMutations,
                    builder: (context, snapshot) {
                      final pendingOutbox = snapshot.data ?? [];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('📦 Drift SQLite Sync Outbox', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A))),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: pendingOutbox.isNotEmpty ? const Color(0xFFFFEDD5) : const Color(0xFFDCFCE7),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${pendingOutbox.length} Queued',
                                    style: TextStyle(color: pendingOutbox.isNotEmpty ? Colors.orange.shade800 : const Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (pendingOutbox.isEmpty)
                              const Text('Outbox is fully synchronized with MongoDB server.', style: TextStyle(color: Color(0xFF64748B), fontSize: 12))
                            else
                              ...pendingOutbox.map((item) => ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    title: Text('Event: ${item.eventType}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                    subtitle: Text('ID: ${item.eventId.substring(0, 8)}... | ${ref.read(outboxSyncControllerProvider.notifier).getStatusMessage(item.syncStatus)}', style: const TextStyle(fontSize: 11)),
                                  )),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  if (!mounted) return;
                                  setState(() => _simulateOffline = false); // Reconnect
                                  await ref.read(outboxSyncControllerProvider.notifier).syncOutboxQueue();
                                  if (!mounted) return;
                                  setState(() {});
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Delivery update synced successfully.'), backgroundColor: Color(0xFF059669)),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.sync_rounded, size: 18),
                                label: const Text('Flush Outbox Queue (Sync)', style: TextStyle(fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0F172A),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statItem(String value, String label) {
    return Container(
      constraints: const BoxConstraints(minWidth: 70),
      child: Column(
        children: [
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
        ],
      ),
    );
  }
}
