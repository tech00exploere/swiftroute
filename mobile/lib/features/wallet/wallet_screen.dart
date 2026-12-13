import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgSoft = Color(0xFFF1F5F9);
    final currentRole = ref.watch(roleProvider);
    final int balancePaise = currentRole == AppRole.customer ? 150000 : 245000;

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
              title: Text(
                currentRole == AppRole.customer ? 'Wallet & Payments' : 'Courier Earnings & Ledger',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF0F172A)),
              ),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Hero Balance Card (High contrast dark slate)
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
                            Text(
                              currentRole == AppRole.customer ? 'CUSTOMER BALANCE' : 'COURIER EARNINGS',
                              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.8),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                currentRole == AppRole.customer ? 'UPI Sandbox' : 'ACID Ledger',
                                style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '₹${(balancePaise / 100).toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        const SizedBox(height: 12),
                        const Row(
                          children: [
                            Icon(Icons.shield_outlined, color: Color(0xFF38BDF8), size: 16),
                            SizedBox(width: 6),
                            Text(
                              'Integer-Paise Double-Entry Settlement Lock',
                              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Quick Actions Row
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(currentRole == AppRole.customer ? 'Opening UPI Payment Gateway (Sandbox)...' : 'Processing Bank Payout Transfer...'),
                                backgroundColor: const Color(0xFF059669),
                              ),
                            );
                          },
                          icon: Icon(currentRole == AppRole.customer ? Icons.add_card_rounded : Icons.account_balance_rounded, size: 18),
                          label: Text(
                            currentRole == AppRole.customer ? 'Top Up Wallet' : 'Withdraw Payout',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: brandBlue,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Primary Bank Account: HDFC Bank A/c ending 8821')),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F172A),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Icon(Icons.settings_outlined, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 3. Itemized Transaction History & Double-Entry Ledger
                  Text(
                    currentRole == AppRole.customer ? 'Recent Payment History' : 'Courier Earnings & Commission Ledger',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 12),

                  // Transaction Cards List
                  if (currentRole == AppRole.customer) ...[
                    _buildTransactionCard(
                      title: 'Parcel Delivery Booking #6501',
                      subtitle: 'Paid via Wallet · Central Hub to Indiranagar',
                      dateTime: 'Today, 6:45 PM',
                      amount: '-₹130.00',
                      isPositive: false,
                      icon: Icons.local_shipping_outlined,
                      iconBg: const Color(0xFFFFE4E6),
                      iconColor: const Color(0xFFE11D48),
                    ),
                    _buildTransactionCard(
                      title: 'Wallet Top-Up via UPI',
                      subtitle: 'Added funds from HDFC Bank A/c 8821',
                      dateTime: 'Yesterday, 4:20 PM',
                      amount: '+₹500.00',
                      isPositive: true,
                      icon: Icons.add_circle_outline_rounded,
                      iconBg: const Color(0xFFDCFCE7),
                      iconColor: const Color(0xFF059669),
                    ),
                    _buildTransactionCard(
                      title: 'Parcel Delivery Booking #6489',
                      subtitle: 'Paid via Wallet · Koramangala to HSR',
                      dateTime: '10 Dec 2026, 2:15 PM',
                      amount: '-₹180.00',
                      isPositive: false,
                      icon: Icons.local_shipping_outlined,
                      iconBg: const Color(0xFFFFE4E6),
                      iconColor: const Color(0xFFE11D48),
                    ),
                  ] else ...[
                    _buildTransactionCard(
                      title: 'Order Settlement #6501',
                      subtitle: 'Credited 85% net payout (Gross ₹130.00)',
                      dateTime: 'Today, 7:00 PM',
                      amount: '+₹110.50',
                      isPositive: true,
                      icon: Icons.arrow_downward_rounded,
                      iconBg: const Color(0xFFDCFCE7),
                      iconColor: const Color(0xFF059669),
                    ),
                    _buildTransactionCard(
                      title: 'Platform Commission Fee (15%)',
                      subtitle: 'Service commission for Order #6501',
                      dateTime: 'Today, 7:00 PM',
                      amount: '-₹19.50',
                      isPositive: false,
                      icon: Icons.remove_circle_outline_rounded,
                      iconBg: const Color(0xFFFEF3C7),
                      iconColor: const Color(0xFFD97706),
                    ),
                    _buildTransactionCard(
                      title: 'Bank Payout Transfer',
                      subtitle: 'Transferred to HDFC Bank A/c 8821',
                      dateTime: 'Yesterday, 6:00 PM',
                      amount: '-₹1,500.00',
                      isPositive: false,
                      icon: Icons.account_balance_rounded,
                      iconBg: const Color(0xFFFFE4E6),
                      iconColor: const Color(0xFFE11D48),
                    ),
                    _buildTransactionCard(
                      title: 'Order Settlement #6489',
                      subtitle: 'Credited 85% net payout (Gross ₹260.00)',
                      dateTime: '10 Dec 2026, 3:30 PM',
                      amount: '+₹221.00',
                      isPositive: true,
                      icon: Icons.arrow_downward_rounded,
                      iconBg: const Color(0xFFDCFCE7),
                      iconColor: const Color(0xFF059669),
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

  Widget _buildTransactionCard({
    required String title,
    required String subtitle,
    required String dateTime,
    required String amount,
    required bool isPositive,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(dateTime, style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            amount,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: isPositive ? const Color(0xFF059669) : const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }
}
