import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  final TextEditingController _descController = TextEditingController();
  String _selectedCategory = 'My package is delayed';
  bool _submitted = false;

  final List<String> _customerCategories = [
    'My package is delayed',
    'Courier cannot be reached',
    'Wrong pickup or drop-off',
    'Package damaged',
    'Payment issue',
    'Cancellation or refund',
    'Other issue',
  ];

  final List<String> _courierCategories = [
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

    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support Center')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          const Text('How can we help you today?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text('Select an issue category and tell us what happened.', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: _selectedCategory,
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
          OutlinedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Photo attachment added successfully.')),
              );
            },
            icon: const Icon(Icons.camera_alt),
            label: const Text('Attach Photo or Evidence'),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () {
              setState(() => _submitted = true);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Support ticket created successfully. Our team will review shortly.'), backgroundColor: Color(0xFF059669)),
              );
            },
            child: const Text('Submit Support Request'),
          ),
          const SizedBox(height: 32),
          const Text('Previous Support Requests', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (!_submitted)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(12)),
              child: const Center(
                child: Text('You haven\'t submitted any support tickets yet. Your requests will appear here.', style: TextStyle(color: Colors.grey)),
              ),
            )
          else
            Card(
              child: ListTile(
                leading: const Icon(Icons.support_agent, color: AppTheme.obsidianslate),
                title: Text(_selectedCategory),
                subtitle: Text('Status: Under Review · Ticket #${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}'),
                trailing: const Chip(label: Text('Open'), backgroundColor: Colors.orangeAccent),
              ),
            ),
        ],
      ),
    );
  }
}
