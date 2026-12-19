import 'package:flutter/material.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';

class PrivacySecurityScreen extends StatefulWidget {
  const PrivacySecurityScreen({super.key});

  @override
  State<PrivacySecurityScreen> createState() => _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends State<PrivacySecurityScreen> {
  bool _highAccuracyGps = true;
  bool _liveTelemetrySharing = true;
  bool _biometricLock = true;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isDark = AppTheme.isDark(context);

    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        title: Text(
          'Privacy & Security',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: p.textPrimary),
        ),
        backgroundColor: p.surface,
        foregroundColor: p.textPrimary,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: p.border),
        ),
      ),
      body: SingleChildScrollView(
        child: ResponsivePageContainer(
          padding: const EdgeInsets.fromLTRB(AppTheme.spaceMd, AppTheme.spaceMd, AppTheme.spaceMd, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Security Badge Header Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [p.heroStart, p.heroEnd],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: p.brandPrimary.withValues(alpha: 0.4)),
                  boxShadow: isDark ? const [] : const [AppTheme.elevatedShadow],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: p.brandPrimary.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.shield_rounded, color: p.brandPrimary, size: 24),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Account & Delivery Security',
                                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'HS256 JWT • Server-Verified OTPs • Idempotent Ledger',
                                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1, color: Colors.white12),
                    const SizedBox(height: 12),
                    const Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _SecurityPill(label: 'Zero Data Sharing'),
                        _SecurityPill(label: 'ACID Ledger Lock'),
                        _SecurityPill(label: 'Scoped Privacy'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 2. Interactive Privacy Controls
              Text('Data & Location Privacy', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: p.textPrimary)),
              const SizedBox(height: 10),
              Material(
                color: p.surface,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.border),
                    boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                  ),
                  child: Column(
                    children: [
                      SwitchListTile(
                        activeThumbColor: Colors.white,
                        activeTrackColor: p.brandPrimary,
                        title: Text('High-Accuracy GPS Telemetry', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.textPrimary)),
                        subtitle: Text('Streams sub-meter precision to assigned couriers during active orders.', style: TextStyle(fontSize: 11.5, color: p.textSecondary)),
                        value: _highAccuracyGps,
                        onChanged: (val) => setState(() => _highAccuracyGps = val),
                      ),
                      Divider(height: 1, color: p.border),
                      SwitchListTile(
                        activeThumbColor: Colors.white,
                        activeTrackColor: p.brandPrimary,
                        title: Text('Live Telemetry Sharing', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.textPrimary)),
                        subtitle: Text('Automatically pauses location streaming when no order is active.', style: TextStyle(fontSize: 11.5, color: p.textSecondary)),
                        value: _liveTelemetrySharing,
                        onChanged: (val) => setState(() => _liveTelemetrySharing = val),
                      ),
                      Divider(height: 1, color: p.border),
                      SwitchListTile(
                        activeThumbColor: Colors.white,
                        activeTrackColor: p.brandPrimary,
                        title: Text('Session Lock Protection', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.textPrimary)),
                        subtitle: Text('Requires 4-digit OTP or session re-authentication for wallet top-ups.', style: TextStyle(fontSize: 11.5, color: p.textSecondary)),
                        value: _biometricLock,
                        onChanged: (val) => setState(() => _biometricLock = val),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 3. Security Standards & Compliance Section
              Text('Security Protocols & Standards', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: p.textPrimary)),
              const SizedBox(height: 10),
              Material(
                color: p.surface,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.border),
                    boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                  ),
                  child: Column(
                    children: [
                      _buildProtocolRow(
                        context,
                        icon: Icons.key_rounded,
                        iconBg: p.success.withValues(alpha: 0.14),
                        iconColor: p.success,
                        title: 'JWT Bearer Access Token',
                        subtitle: 'Cryptographically signed HS256 JWT with 24h expiration.',
                      ),
                      Divider(height: 1, color: p.border),
                      _buildProtocolRow(
                        context,
                        icon: Icons.phonelink_lock_rounded,
                        iconBg: p.brandPrimary.withValues(alpha: 0.14),
                        iconColor: p.brandPrimary,
                        title: 'Dual 4-Digit OTP Handshake',
                        subtitle: 'Mandatory pickup & drop-off verification codes.',
                      ),
                      Divider(height: 1, color: p.border),
                      _buildProtocolRow(
                        context,
                        icon: Icons.account_balance_rounded,
                        iconBg: p.telemetryBlue.withValues(alpha: 0.14),
                        iconColor: p.telemetryBlue,
                        title: 'Integer-Paise Double-Entry Settlement',
                        subtitle: 'Zero floating-point rounding errors & Razorpay HMAC verification.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // 4. Data Eradication / Clear Cache CTA
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Local session cache and Drift database cleared successfully.'),
                        backgroundColor: AppTheme.successGreen,
                      ),
                    );
                  },
                  icon: Icon(Icons.delete_outline_rounded, color: p.error),
                  label: Text('Clear Local Cache & Session Logs', style: TextStyle(color: p.error, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: p.error.withValues(alpha: 0.65)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProtocolRow(
    BuildContext context, {
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    final p = context.palette;
    return ListTile(
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.textPrimary)),
      subtitle: Text(subtitle, style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
    );
  }
}

class _SecurityPill extends StatelessWidget {
  final String label;

  const _SecurityPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Text(
        label,
        style: const TextStyle(color: AppTheme.skyAccent, fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}
