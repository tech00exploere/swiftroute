import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  final TextEditingController _descController = TextEditingController();
  String _selectedCategory = 'My package is delayed';
  final List<Map<String, String>> _tickets = [];

  final List<String> _customerCategories = const [
    'My package is delayed',
    'Courier cannot be reached',
    'Wrong pickup or drop-off',
    'Package damaged',
    'Payment issue',
    'Cancellation or refund',
    'Other issue',
  ];

  final List<String> _courierCategories = const [
    'Customer unavailable',
    'Pickup location problem',
    'Delivery address incorrect',
    'Package issue',
    'Payment or settlement problem',
    'Technical issue',
    'Safety concern',
  ];

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentRole = ref.watch(roleProvider);
    final categories = currentRole == AppRole.customer ? _customerCategories : _courierCategories;
    final activeCategory = categories.contains(_selectedCategory) ? _selectedCategory : categories.first;

    return Scaffold(
      backgroundColor: AppTheme.canvasBg,
      body: SingleChildScrollView(
        child: ResponsivePageContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.obsidianslate),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text('Help & Support Center', style: AppTheme.headingLg),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.cardWhite,
                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  border: Border.all(color: AppTheme.borderSubtle),
                  boxShadow: const [AppTheme.cardShadow],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('How can we help you today?', style: AppTheme.headingMd),
                    const SizedBox(height: 4),
                    const Text('Select an issue category and describe what happened.', style: AppTheme.caption),
                    const SizedBox(height: 18),
                    DropdownButtonFormField<String>(
                      initialValue: activeCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Issue Category'),
                      items: categories.map((cat) {
                        return DropdownMenuItem(value: cat, child: Text(cat));
                      }).toList(),
                      onChanged: (val) => setState(() => _selectedCategory = val ?? categories.first),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _descController,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Describe your issue in detail',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Photo attachment added.')),
                          );
                        },
                        icon: const Icon(Icons.camera_alt_outlined, size: 18),
                        label: const Text('Attach Photo or Evidence'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          if (_descController.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please describe your issue before submitting.'),
                                backgroundColor: AppTheme.errorRed,
                              ),
                            );
                            return;
                          }
                          setState(() {
                            _tickets.insert(0, {
                              'category': activeCategory,
                              'id': DateTime.now().millisecondsSinceEpoch.toString().substring(7),
                            });
                            _descController.clear();
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Support ticket submitted. Our team will review shortly.'),
                              backgroundColor: AppTheme.successGreen,
                            ),
                          );
                        },
                        child: const Text('Submit Support Request'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const Text('Previous Support Requests', style: AppTheme.headingMd),
              const SizedBox(height: 12),
              if (_tickets.isEmpty)
                const EmptyStateCard(
                  icon: Icons.support_agent_rounded,
                  title: 'No Support Tickets Yet',
                  subtitle: 'Tickets you submit will appear here along with their review status.',
                )
              else
                ..._tickets.map((t) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: const Icon(Icons.support_agent_rounded, color: AppTheme.obsidianslate),
                        title: Text(t['category']!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text('Under Review · Ticket #${t['id']}', style: AppTheme.caption),
                        trailing: const DeliveryStatusBadge(status: 'OPEN'),
                      ),
                    )),
            ],
          ),
        ),
      ),
    );
  }
}
