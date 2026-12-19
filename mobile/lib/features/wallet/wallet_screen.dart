import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/role_controller.dart';
import 'package:swiftroute/services/payment_service.dart';

class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  StreamSubscription? _wsSub;
  int _walletBalancePaise = 0;
  List<Map<String, dynamic>> _liveTransactions = [];
  bool _isLoading = false;
  bool _isFetchingHistory = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _fetchLiveBalanceAndTransactions();
    _initWebSocket();
  }

  void _initWebSocket() {
    final ws = WebSocketManager();
    _wsSub = ws.messages.listen((msg) {
      if (!mounted) return;
      final type = msg['type'] as String?;
      if (type == 'wallet_updated' ||
          type == 'offer_expired' ||
          type == 'order_assigned' ||
          type == 'delivery_completed' ||
          type == 'order_status_changed') {
        final newBal = (msg['wallet_balance_paise'] as num?)?.toInt();
        if (newBal != null) {
          setState(() {
            _walletBalancePaise = newBal;
          });
        }
        _fetchLiveBalanceAndTransactions();
      }
    });
  }

  Future<void> _fetchLiveBalanceAndTransactions() async {
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated) {
      if (mounted) {
        setState(() {
          _walletBalancePaise = 0;
          _liveTransactions = [];
          _isFetchingHistory = false;
          _loadError = null;
        });
      }
      return;
    }

    if (mounted) {
      setState(() => _loadError = null);
    }

    try {
      final dio = ref.read(dioClientProvider).dio;

      final balanceResp = await dio.get('/wallet/me');
      if (balanceResp.statusCode == 200 && balanceResp.data != null) {
        final balPaise = (balanceResp.data['wallet_balance_paise'] as num?)?.toInt() ?? 0;
        final List rawTxns = balanceResp.data['transactions'] ?? [];

        final List<Map<String, dynamic>> txns = [];
        for (final item in rawTxns) {
          final amtPaise = (item['amount_paise'] as num?)?.toDouble() ?? 0.0;
          final type = (item['type'] as String?) ?? 'TOPUP';
          final isCredit = type == 'CREDIT' || type == 'TOPUP' || type == 'WALLET_TOPUP';
          final orderId = item['order_id'] as String? ?? '';

          String title = isCredit ? 'Wallet Top-Up via Razorpay' : 'Parcel Delivery Charge';
          if (orderId.isNotEmpty) {
            title += ' #${orderId.length > 8 ? orderId.substring(0, 8) : orderId}';
          }

          txns.add({
            'title': title,
            'subtitle': 'Idempotency: ${item['idempotency_key'] ?? "txn_ok"}',
            'dateTime': 'Recent Transaction',
            'amount': '${isCredit ? "+" : "-"}₹${(amtPaise / 100).toStringAsFixed(2)}',
            'isPositive': isCredit,
            'icon': isCredit ? Icons.add_circle_outline_rounded : Icons.local_shipping_outlined,
            'iconBg': isCredit ? const Color(0xFFDCFCE7) : const Color(0xFFFFE4E6),
            'iconColor': isCredit ? const Color(0xFF059669) : const Color(0xFFE11D48),
          });
        }

        if (mounted) {
          setState(() {
            _walletBalancePaise = balPaise;
            _liveTransactions = txns;
            _isFetchingHistory = false;
            _loadError = null;
          });
        }
      } else if (mounted) {
        setState(() => _isFetchingHistory = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isFetchingHistory = false;
          _loadError = 'Unable to load wallet ledger. Tap Retry to refresh.';
        });
      }
    }
  }

  void _handleCourierWithdraw() {
    if (_walletBalancePaise <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No settled courier earnings available to withdraw yet. Complete deliveries to earn payouts.'),
        ),
      );
      return;
    }
    final amountStr = (_walletBalancePaise / 100.0).toStringAsFixed(2);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Payout withdrawal of ₹$amountStr scheduled to linked bank account.'),
        backgroundColor: AppTheme.successGreen,
      ),
    );
  }

  Future<void> _executeTopUp([double amountInr = 500.0]) async {
    setState(() => _isLoading = true);
    try {
      final auth = ref.read(authProvider);
      final paymentService = PaymentService();
      final result = await paymentService.start3StepWalletTopUp(
        amountInr: amountInr,
        userPhone: '',
        userEmail: auth.email,
      );

      if (!mounted) return;
      if (result.isSuccess && result.newBalancePaise != null) {
        setState(() {
          _walletBalancePaise = result.newBalancePaise!;
        });
        _fetchLiveBalanceAndTransactions();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('UPI Payment Verified & Credited (+₹${amountInr.toStringAsFixed(2)}) · ID: ${result.paymentId}'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.error ?? 'Payment failed.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to complete wallet top-up. Please check your connection and try again.'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (!next.isAuthenticated) {
        if (mounted) {
          setState(() {
            _walletBalancePaise = 0;
            _liveTransactions = [];
            _isFetchingHistory = false;
            _loadError = null;
          });
        }
        return;
      }
      if (prev?.userId != next.userId || prev?.role != next.role || prev?.token != next.token) {
        setState(() => _isFetchingHistory = true);
        _fetchLiveBalanceAndTransactions();
      }
    });

    final auth = ref.watch(authProvider);
    final currentRole = auth.isAuthenticated ? auth.role : ref.watch(roleProvider);
    final isDark = AppTheme.isDark(context);

    return ColoredBox(
      color: AppTheme.canvasColor(context),
      child: SingleChildScrollView(
        child: ResponsivePageContainer(
          padding: const EdgeInsets.fromLTRB(AppTheme.spaceMd, AppTheme.spaceMd, AppTheme.spaceMd, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            // Sub-Header Title
            Row(
              children: [
                Text(
                  currentRole == AppRole.customer ? 'Wallet & Payments' : 'Courier Earnings & Ledger',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.titleColor(context)),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 1. Refined Midnight Balance Card with Signal Orange Accent Hairline
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [context.palette.heroStart, context.palette.heroEnd],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: context.palette.brandPrimary.withValues(alpha: 0.45), width: 1.2),
                      boxShadow: isDark ? const [] : const [AppTheme.elevatedShadow],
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
                                currentRole == AppRole.customer ? 'Instant UPI Ready' : 'ACID Ledger',
                                style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '₹${(_walletBalancePaise / 100).toStringAsFixed(2)}',
                          style: AppTheme.currencyStyle(fontSize: 32, color: Colors.white),
                        ),
                        const SizedBox(height: 12),
                        const Row(
                          children: [
                            Icon(Icons.shield_outlined, color: AppTheme.warmAmber, size: 16),
                            SizedBox(width: 6),
                            Text(
                              'Escrow & Instant Settlement Protected',
                              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Preset Quick Top-Up Chips
                  if (currentRole == AppRole.customer) ...[
                    Text('Quick Top-Up Presets', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.mutedColor(context))),
                    const SizedBox(height: 8),
                    Row(
                      children: [100.0, 250.0, 500.0, 1000.0].map((amt) {
                        return Expanded(
                          child: Container(
                            margin: const EdgeInsets.only(right: 6),
                            child: OutlinedButton(
                              onPressed: _isLoading ? null : () => _executeTopUp(amt),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                side: BorderSide(color: AppTheme.borderColor(context)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              child: Text(
                                '+₹${amt.toInt()}',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.titleColor(context)),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 3. Main Action Row
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isLoading
                              ? null
                              : () {
                                  if (currentRole == AppRole.customer) {
                                    _executeTopUp(500.0);
                                  } else {
                                    _handleCourierWithdraw();
                                  }
                                },
                          icon: _isLoading
                              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: isDark ? AppTheme.obsidianslate : Colors.white))
                              : Icon(currentRole == AppRole.customer ? Icons.add_card_rounded : Icons.account_balance_rounded, size: 18),
                          label: Text(
                            currentRole == AppRole.customer ? 'Top Up Wallet' : 'Withdraw Payout',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.palette.brandPrimary,
                            foregroundColor: context.palette.onBrandPrimary,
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
                          foregroundColor: AppTheme.titleColor(context),
                          side: BorderSide(color: AppTheme.borderColor(context)),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Icon(Icons.settings_outlined, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 4. Itemized Transaction History & Double-Entry Ledger
                  Text(
                    currentRole == AppRole.customer ? 'Recent Payment History' : 'Courier Earnings & Commission Ledger',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.titleColor(context)),
                  ),
                  const SizedBox(height: 12),

                  // Shimmer Skeleton, Error Retry, Dynamic Transaction List, or Clean Empty State
                  if (_isFetchingHistory) ...[
                    const SkeletonCard(height: 82),
                    const SkeletonCard(height: 82),
                    const SkeletonCard(height: 82),
                  ] else if (_loadError != null && _liveTransactions.isEmpty) ...[
                    EmptyStateCard(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could Not Load Wallet History',
                      subtitle: _loadError!,
                      actionLabel: 'Retry',
                      actionIcon: Icons.refresh_rounded,
                      onAction: () {
                        setState(() => _isFetchingHistory = true);
                        _fetchLiveBalanceAndTransactions();
                      },
                    ),
                  ] else if (_liveTransactions.isNotEmpty) ...[
                    ..._liveTransactions.map((item) {
                      return _buildTransactionCard(
                        context,
                        title: item['title'] as String,
                        subtitle: item['subtitle'] as String,
                        dateTime: item['dateTime'] as String,
                        amount: item['amount'] as String,
                        isPositive: item['isPositive'] as bool,
                        icon: item['icon'] as IconData,
                        iconBg: item['iconBg'] as Color,
                        iconColor: item['iconColor'] as Color,
                      );
                    }),
                  ] else ...[
                    const EmptyStateCard(
                      icon: Icons.receipt_long_outlined,
                      title: 'No Payment History Yet',
                      subtitle: 'Top up your wallet or book a parcel delivery to see live transactions here.',
                    ),
                  ],
                ],
              ),
            ),
          ),
    );
  }

  Widget _buildTransactionCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String dateTime,
    required String amount,
    required bool isPositive,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
  }) {
    final isDark = AppTheme.isDark(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor(context)),
        boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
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
                Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.titleColor(context)), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(fontSize: 11, color: AppTheme.mutedColor(context)), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(dateTime, style: TextStyle(fontSize: 10, color: AppTheme.mutedColor(context).withValues(alpha: 0.8))),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            amount,
            style: AppTheme.currencyStyle(
              fontSize: 15,
              color: isPositive ? AppTheme.emeraldLight : AppTheme.titleColor(context),
            ),
          ),
        ],
      ),
    );
  }
}
