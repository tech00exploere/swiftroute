import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:video_player/video_player.dart';

/// Tracks whether the startup showcase video/intro has already completed in this session.
final introCompletedProvider = StateProvider<bool>((ref) => false);

/// Full-screen startup showcase covering the entire viewport before
/// transitioning smoothly into the SwiftRoute Welcome / Login screen.
class StarterIntroScreen extends ConsumerStatefulWidget {
  const StarterIntroScreen({
    super.key,
    this.assetPath = 'assets/images/starter.png',
  });

  final String assetPath;

  @override
  ConsumerState<StarterIntroScreen> createState() => _StarterIntroScreenState();
}

class _StarterIntroScreenState extends ConsumerState<StarterIntroScreen> {
  VideoPlayerController? _controller;
  Timer? _fallbackTimer;
  Timer? _imageProgressTimer;
  bool _isReady = false;
  bool _isMuted = true;
  bool _hasCompleted = false;
  bool _isImage = false;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _checkFileTypeAndInit();
  }

  bool get _checkIsImage {
    final lower = widget.assetPath.toLowerCase();
    return lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.webp');
  }

  Future<void> _checkFileTypeAndInit() async {
    if (_checkIsImage) {
      _isImage = true;
      _isReady = true;
      setState(() {});
      _startImageTimer();
      return;
    }

    // Safety fallback timer for video
    _fallbackTimer = Timer(const Duration(seconds: 9), _finishIntro);

    try {
      final controller = VideoPlayerController.asset(widget.assetPath);
      _controller = controller;
      await controller.initialize();
      await controller.setLooping(false);
      await controller.setVolume(0.0);

      controller.addListener(_onVideoTick);
      await controller.play();

      if (!mounted) {
        controller.removeListener(_onVideoTick);
        await controller.dispose();
        return;
      }

      final duration = controller.value.duration;
      if (duration > Duration.zero) {
        _fallbackTimer?.cancel();
        _fallbackTimer = Timer(duration + const Duration(milliseconds: 900), _finishIntro);
      }

      setState(() {
        _isReady = controller.value.isInitialized;
      });
    } catch (_) {
      _startImageTimer();
    }
  }

  void _startImageTimer() {
    const totalMs = 3500;
    const intervalMs = 50;
    int elapsed = 0;

    _imageProgressTimer?.cancel();
    _imageProgressTimer = Timer.periodic(const Duration(milliseconds: intervalMs), (t) {
      if (!mounted || _hasCompleted) {
        t.cancel();
        return;
      }
      elapsed += intervalMs;
      final nextProgress = (elapsed / totalMs).clamp(0.0, 1.0);
      setState(() => _progress = nextProgress);
      if (elapsed >= totalMs) {
        t.cancel();
        _finishIntro();
      }
    });
  }

  void _onVideoTick() {
    final controller = _controller;
    if (controller == null || !mounted || _hasCompleted) return;

    final val = controller.value;
    final totalMs = val.duration.inMilliseconds;
    if (totalMs > 0) {
      final posMs = val.position.inMilliseconds.clamp(0, totalMs);
      final nextProgress = posMs / totalMs;
      if ((nextProgress - _progress).abs() >= 0.015 || nextProgress >= 1.0) {
        setState(() => _progress = nextProgress);
      }
      if (val.isCompleted || posMs >= totalMs - 120) {
        _finishIntro();
      }
    }
  }

  Future<void> _toggleMute() async {
    final controller = _controller;
    if (controller == null || !_isReady || _isImage) return;
    final nextMuted = !_isMuted;
    await controller.setVolume(nextMuted ? 0.0 : 1.0);
    if (mounted) setState(() => _isMuted = nextMuted);
  }

  void _finishIntro() {
    if (_hasCompleted || !mounted) return;
    _hasCompleted = true;
    _fallbackTimer?.cancel();
    _imageProgressTimer?.cancel();
    ref.read(introCompletedProvider.notifier).state = true;
    context.go('/welcome');
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _imageProgressTimer?.cancel();
    _controller?.removeListener(_onVideoTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final showVideo = !_isImage && _isReady && controller != null && controller.value.size.width > 0;
    final showImage = _isImage || (!_isReady && _isImage);

    return Scaffold(
      backgroundColor: AppTheme.obsidianslate,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Base Background Layer
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0A0F1D), Color(0xFF0E1525), Color(0xFF172542)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),

          // Full-Screen Image Showcase Layer
          if (showImage)
            Positioned.fill(
              child: Image.asset(
                widget.assetPath,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Image.asset(
                  'assets/images/homepagesw.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),

          // Full-Screen Edge-to-Edge Video Layer
          if (showVideo)
            Positioned.fill(
              child: FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              ),
            ),

          // Subtle Dark Gradient Vignette for crisp text contrast
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.25, 0.72, 1.0],
                  colors: [
                    AppTheme.obsidianslate.withValues(alpha: 0.65),
                    Colors.transparent,
                    Colors.transparent,
                    AppTheme.obsidianslate.withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),
          ),

          // Top Safe Overlay: Brand + Mute + Skip
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SwiftRouteWordmark(logoSize: 30, fontSize: 19),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showVideo) ...[
                            Material(
                              color: AppTheme.obsidianslate.withValues(alpha: 0.6),
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _toggleMute,
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Icon(
                                    _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Material(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            child: InkWell(
                              key: const Key('intro_skip_btn'),
                              borderRadius: BorderRadius.circular(999),
                              onTap: _finishIntro,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Skip',
                                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(Icons.arrow_forward_rounded, color: AppTheme.accentOrangeLight, size: 16),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                  // Bottom Safe Overlay: Progress Bar + Continue CTA
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'SwiftRoute Live Fleet',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Hyperlocal parcel delivery & real-time GPS dispatch',
                          style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13),
                        ),
                        const SizedBox(height: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: _progress.clamp(0.0, 1.0),
                            minHeight: 3.5,
                            backgroundColor: Colors.white.withValues(alpha: 0.2),
                            valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accentOrange),
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            key: const Key('intro_continue_btn'),
                            onPressed: _finishIntro,
                            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                            label: const Text('Continue to Login', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.accentOrange,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
