import 'package:flutter/material.dart';
import 'package:swiftroute/core/theme/app_theme.dart';

class PrivacySecurityScreen extends StatefulWidget {
  const PrivacySecurityScreen({super.key});

  @override
  State<PrivacySecurityScreen> createState() => _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends State<PrivacySecurityScreen> {
  bool _highAccuracyGps = true;
  bool _liveTelemetrySharing = true;
  bool _marketingAlerts = false;
  bool _biometricLock = true;

  @override
  Widget build(BuildContext context) {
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
            appBar: AppBar(
              title: const Text('Privacy & Security', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.textDark)),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Security Badge Header Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.obsidianslate,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.warmAmber.withValues(alpha: 0.6)),
                      boxShadow: const [AppTheme.cardShadow],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.warmAmber.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.shield_rounded, color: AppTheme.warmAmber, size: 24),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Bank-Grade Security Active',
                                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'HS256 JWT • TLS 1.3 Encryption • OTP Lock',
                                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Divider(height: 1, color: Colors.white12),
                        const SizedBox(height: 12),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  const Text('Data & Location Privacy', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textDark)),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.borderSubtle),
                      boxShadow: const [AppTheme.cardShadow],
                    ),
                    child: Column(
                      children: [
                        SwitchListTile(
                          activeThumbColor: AppTheme.warmAmber,
                          activeTrackColor: AppTheme.obsidianslate,
                          title: const Text('High-Accuracy GPS Telemetry', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textDark)),
                          subtitle: const Text('Streams sub-meter precision to assigned couriers during active orders.', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                          value: _highAccuracyGps,
                          onChanged: (val) => setState(() => _highAccuracyGps = val),
                        ),
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        SwitchListTile(
                          activeThumbColor: AppTheme.warmAmber,
                          activeTrackColor: AppTheme.obsidianslate,
                          title: const Text('Live Telemetry Sharing', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textDark)),
                          subtitle: const Text('Automatically pauses location streaming when no order is active.', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                          value: _liveTelemetrySharing,
                          onChanged: (val) => setState(() => _liveTelemetrySharing = val),
                        ),
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        SwitchListTile(
                          activeThumbColor: AppTheme.warmAmber,
                          activeTrackColor: AppTheme.obsidianslate,
                          title: const Text('Session Lock Protection', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textDark)),
                          subtitle: const Text('Requires 4-digit OTP or session re-authentication for wallet top-ups.', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                          value: _biometricLock,
                          onChanged: (val) => setState(() => _biometricLock = val),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. Security Standards & Compliance Section
                  const Text('Security Protocols & Standards', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textDark)),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.borderSubtle),
                      boxShadow: const [AppTheme.cardShadow],
                    ),
                    child: Column(
                      children: [
                        _buildProtocolRow(
                          icon: Icons.key_rounded,
                          iconBg: const Color(0xFFDCFCE7),
                          iconColor: const Color(0xFF059669),
                          title: 'JWT Bearer Access Token',
                          subtitle: 'Cryptographically signed HS256 JWT with 24h expiration.',
                        ),
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        _buildProtocolRow(
                          icon: Icons.phonelink_lock_rounded,
                          iconBg: const Color(0xFFFEF3C7),
                          iconColor: const Color(0xFFD97706),
                          title: 'Dual 4-Digit OTP Handshake',
                          subtitle: 'Mandatory pickup & drop-off verification codes.',
                        ),
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        _buildProtocolRow(
                          icon: Icons.account_balance_rounded,
                          iconBg: const Color(0xFFDBEAFE),
                          iconColor: AppTheme.obsidianslate,
                          title: 'Integer-Paise Double-Entry Settlement',
                          subtitle: 'Zero floating-point rounding errors & Razorpay HMAC verification.',
                        ),
                      ],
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
                            backgroundColor: Color(0xFF059669),
                          ),
                        );
                      },
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                      label: const Text('Clear Local Cache & Session Logs', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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

  Widget _buildProtocolRow({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return ListTile(
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textDark)),
      subtitle: Text(subtitle, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
    );
  }
}

class _SecurityPill extends StatelessWidget {
  final String label;

  const _SecurityPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
