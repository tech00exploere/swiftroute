import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

class SupportMessage {
  final String text;
  final bool isUser;
  final String time;
  final String? model;

  SupportMessage({
    required this.text,
    required this.isUser,
    required this.time,
    this.model,
  });
}

class SupportChatSheet extends ConsumerStatefulWidget {
  const SupportChatSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const SupportChatSheet(),
    );
  }

  @override
  ConsumerState<SupportChatSheet> createState() => _SupportChatSheetState();
}

class _SupportChatSheetState extends ConsumerState<SupportChatSheet> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<SupportMessage> _messages = [];
  bool _isLoading = false;

  final List<String> _quickActionChips = [
    'Where is my parcel?',
    'Check wallet balance',
    'Cancel active order',
    'Payment issue',
  ];

  @override
  void initState() {
    super.initState();
    // Welcome message
    _messages.add(
      SupportMessage(
        text: 'Hello! I am your SwiftRoute AI Care Assistant grounded in your real-time orders & wallet. How can I help you today?',
        isUser: false,
        time: 'Just now',
        model: 'gemini-2.5-flash',
      ),
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty || _isLoading) return;

    final userRole = ref.read(roleProvider);
    final roleStr = userRole.name.toUpperCase();

    final nowTime = '${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}';

    setState(() {
      _messages.add(SupportMessage(text: text.trim(), isUser: true, time: nowTime));
      _isLoading = true;
    });

    _messageController.clear();
    _scrollToBottom();

    try {
      final auth = ref.read(authProvider);
      final dio = ref.read(dioClientProvider).dio;
      final response = await dio.post('/support/chat', data: {
        'user_id': auth.userId.isNotEmpty ? auth.userId : roleStr.toLowerCase(),
        'role': roleStr,
        'message': text.trim(),
      });

      if (!mounted) return;

      if (response.statusCode == 200 && response.data != null) {
        final reply = response.data['reply'] as String? ?? 'I have received your request.';
        final model = response.data['model'] as String? ?? 'gemini-2.5-flash';

        setState(() {
          _messages.add(SupportMessage(text: reply, isUser: false, time: nowTime, model: model));
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          SupportMessage(
            text: 'Connection Error: Unable to reach AI support assistant. Please try again.',
            isUser: false,
            time: nowTime,
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        _scrollToBottom();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgDark = Color(0xFF0F172A);
    const bgSoft = Color(0xFFF8FAFC);

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: bgSoft,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // 1. Drag Handle & Header Card
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: const BoxDecoration(
                  color: bgDark,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white30,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: brandBlue.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.support_agent_rounded, color: Color(0xFF38BDF8), size: 24),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SwiftRoute AI Customer Care',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Grounded in MongoDB Atlas Live Orders & Wallet',
                                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white70),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // 2. Quick Action Chips Row
              Container(
                height: 44,
                color: Colors.white,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  scrollDirection: Axis.horizontal,
                  itemCount: _quickActionChips.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final chipText = _quickActionChips[i];
                    return ActionChip(
                      label: Text(chipText, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: bgDark)),
                      backgroundColor: const Color(0xFFEFF6FF),
                      side: const BorderSide(color: Color(0xFFBFDBFE)),
                      onPressed: () => _sendMessage(chipText),
                    );
                  },
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),

              // 3. Message List
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: _messages.length,
                  itemBuilder: (ctx, index) {
                    final msg = _messages[index];
                    return _buildBubble(msg);
                  },
                ),
              ),

              // Loading Typing Indicator
              if (_isLoading)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: brandBlue),
                      ),
                      const SizedBox(width: 8),
                      Text('AI Assistant thinking...', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    ],
                  ),
                ),

              // 4. Input Text Bar
              Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        onSubmitted: _sendMessage,
                        textInputAction: TextInputAction.send,
                        decoration: InputDecoration(
                          hintText: 'Ask about parcel status, wallet, or policies...',
                          hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          filled: true,
                          fillColor: const Color(0xFFF1F5F9),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FloatingActionButton.small(
                      onPressed: () => _sendMessage(_messageController.text),
                      backgroundColor: brandBlue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      child: const Icon(Icons.send_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBubble(SupportMessage msg) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgDark = Color(0xFF0F172A);

    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: msg.isUser ? brandBlue : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: msg.isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: msg.isUser ? Radius.zero : const Radius.circular(16),
          ),
          border: msg.isUser ? null : Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!msg.isUser) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.auto_awesome, color: Color(0xFF2563EB), size: 14),
                  const SizedBox(width: 4),
                  Text(
                    msg.model ?? 'Gemini Grounded',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10, color: Color(0xFF2563EB)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            Text(
              msg.text,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: msg.isUser ? Colors.white : bgDark,
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                msg.time,
                style: TextStyle(
                  fontSize: 10,
                  color: msg.isUser ? Colors.white70 : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
