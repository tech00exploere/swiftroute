import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/features/courier_flow/outbox_sync_controller.dart';

class ActiveDeliveryScreen extends ConsumerStatefulWidget {
  const ActiveDeliveryScreen({super.key, this.activeOrderId = "650123456789012345678901"});

  final String? activeOrderId;

  @override
  ConsumerState<ActiveDeliveryScreen> createState() => _ActiveDeliveryScreenState();
}

class _ActiveDeliveryScreenState extends ConsumerState<ActiveDeliveryScreen> {
  String _workflowStage = 'NAVIGATE_TO_PICKUP'; // NAVIGATE_TO_PICKUP, CONFIRM_PICKUP, IN_TRANSIT, COMPLETE_DELIVERY
  final TextEditingController _otpController = TextEditingController();
  bool _isUploadingProof = false;
  String? _proofPath;

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _advanceMilestone(String nextStage) async {
    if (!mounted) return;
    setState(() => _workflowStage = nextStage);

    final payload = {
      "endpoint": '/deliveries/${widget.activeOrderId ?? "650123456789012345678901"}/events',
      "delivery_id": widget.activeOrderId ?? "650123456789012345678901",
      "event_type": nextStage,
      "timestamp": DateTime.now().toIso8601String(),
    };

    await ref.read(outboxSyncControllerProvider.notifier).queueDeliveryEvent(
          widget.activeOrderId ?? "650123456789012345678901",
          nextStage,
          payload,
        );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Milestone updated to ${nextStage.replaceAll('_', ' ')} (Queued/Synced via Drift)'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    }
  }

  void _simulateCameraCapture() {
    setState(() => _isUploadingProof = true);
    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {
        _isUploadingProof = false;
        _proofPath = './storage/proofs/delivery_proof_${DateTime.now().millisecondsSinceEpoch}.jpg';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Delivery proof photo captured & attached successfully.'), backgroundColor: Color(0xFF059669)),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgSoft = Color(0xFFF1F5F9);
    final String activeId = widget.activeOrderId ?? "650123456789012345678901";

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
              title: Text('Active Delivery #${activeId.substring(0, 8)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF0F172A))),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Active Job Header Card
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
                            Text('Active Job #${activeId.substring(0, 8)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: _workflowStage == 'COMPLETE_DELIVERY' ? const Color(0xFF059669) : brandBlue,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _workflowStage.replaceAll('_', ' '),
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Row(
                          children: [
                            Icon(Icons.circle, color: Color(0xFF10B981), size: 12),
                            SizedBox(width: 8),
                            Expanded(child: Text('Pickup: Central Hub, M.G. Road', style: TextStyle(color: Colors.white70, fontSize: 13), overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Row(
                          children: [
                            Icon(Icons.location_on, color: Color(0xFFEF4444), size: 14),
                            SizedBox(width: 8),
                            Expanded(child: Text('Drop-off: Indiranagar 100ft Rd', style: TextStyle(color: Colors.white70, fontSize: 13), overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Workflow Stage Step Details Card
                  Container(
                    padding: const EdgeInsets.all(18),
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
                        if (_workflowStage == 'NAVIGATE_TO_PICKUP') ...[
                          const Text('Stage 1: Navigate to Pickup Location', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
                          const SizedBox(height: 8),
                          const Text('Sender: Priyanshu Sharma (+91 98765 43210)\nAddress: Central Hub, M.G. Road, Bangalore\nDistance: 1.2 km away (4 mins)', style: TextStyle(color: Color(0xFF64748B), height: 1.4)),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: () => _advanceMilestone('CONFIRM_PICKUP'),
                              icon: const Icon(Icons.pin_drop),
                              label: const Text('Arrived at Pickup — Confirm OTP', style: TextStyle(fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: brandBlue,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                        ] else if (_workflowStage == 'CONFIRM_PICKUP') ...[
                          const Text('Stage 2: Confirm Package Pickup', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
                          const SizedBox(height: 8),
                          const Text('Ask sender for their 4-digit pickup code (e.g. 4892):', style: TextStyle(color: Color(0xFF64748B))),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _otpController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Enter 4-Digit Pickup OTP',
                              prefixIcon: Icon(Icons.lock_outline, color: brandBlue),
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: () => _advanceMilestone('IN_TRANSIT'),
                              icon: const Icon(Icons.check_circle_outline),
                              label: const Text('Verify OTP & Start In Transit', style: TextStyle(fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.indigo,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                        ] else if (_workflowStage == 'IN_TRANSIT') ...[
                          const Text('Stage 3: Package in Transit', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
                          const SizedBox(height: 8),
                          const Text('Recipient: Rajesh (+91 91234 56789)\nAddress: Indiranagar 100ft Rd, Bangalore\nDistance: 3.4 km (10 mins)', style: TextStyle(color: Color(0xFF64748B), height: 1.4)),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: () => _advanceMilestone('COMPLETE_DELIVERY'),
                              icon: const Icon(Icons.flag_outlined),
                              label: const Text('Arrived at Destination — Complete', style: TextStyle(fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                        ] else if (_workflowStage == 'COMPLETE_DELIVERY') ...[
                          const Text('Stage 4: Proof of Delivery & OTP Verification', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
                          const SizedBox(height: 8),
                          const Text('Capture a photograph of the package at destination:', style: TextStyle(color: Color(0xFF64748B))),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _isUploadingProof ? null : _simulateCameraCapture,
                            icon: _isUploadingProof ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.camera_alt),
                            label: Text(_proofPath != null ? 'Photo Attached ✓ (Tap to Retake)' : 'Capture Proof Photo'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: brandBlue,
                              side: BorderSide(color: brandBlue.withValues(alpha: 0.3)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: _proofPath == null
                                  ? null
                                  : () {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Delivery completed! Net earnings ₹110.50 credited.'), backgroundColor: Color(0xFF059669)),
                                      );
                                      context.go('/courier');
                                    },
                              icon: const Icon(Icons.check_circle_outline),
                              label: const Text('Finalize Delivery & Settle Earnings', style: TextStyle(fontWeight: FontWeight.bold)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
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

                  // Return to Courier Radar
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/courier'),
                      icon: const Icon(Icons.radar),
                      label: const Text('Return to Courier Radar', style: TextStyle(fontWeight: FontWeight.bold)),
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
