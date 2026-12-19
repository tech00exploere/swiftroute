import 'package:flutter/material.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:video_player/video_player.dart';

/// Looping muted showcase video banner for the initial SwiftRoute Welcome screen.
/// Falls back smoothly to the static fleet banner while initializing or when playback is unavailable.
class StarterVideoBanner extends StatefulWidget {
  const StarterVideoBanner({
    super.key,
    this.assetPath = 'assets/images/starter.mp4',
    this.height = 200,
  });

  final String assetPath;
  final double height;

  @override
  State<StarterVideoBanner> createState() => _StarterVideoBannerState();
}

class _StarterVideoBannerState extends State<StarterVideoBanner> {
  VideoPlayerController? _controller;
  bool _isReady = false;
  bool _isMuted = true;
  bool _isPlaying = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      final controller = VideoPlayerController.asset(widget.assetPath);
      _controller = controller;
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0.0);
      await controller.play();

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _isReady = controller.value.isInitialized;
        _isPlaying = controller.value.isPlaying;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isReady = false;
        });
      }
    }
  }

  Future<void> _togglePlayPause() async {
    final controller = _controller;
    if (controller == null || !_isReady) return;
    if (controller.value.isPlaying) {
      await controller.pause();
      if (mounted) setState(() => _isPlaying = false);
    } else {
      await controller.play();
      if (mounted) setState(() => _isPlaying = true);
    }
  }

  Future<void> _toggleMute() async {
    final controller = _controller;
    if (controller == null || !_isReady) return;
    final nextMuted = !_isMuted;
    await controller.setVolume(nextMuted ? 0.0 : 1.0);
    if (mounted) setState(() => _isMuted = nextMuted);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _buildFallbackImage() {
    return Image.asset(
      'assets/images/homepagesw.png',
      width: double.infinity,
      height: widget.height,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        return Image.asset(
          'assets/images/homepage.png',
          width: double.infinity,
          height: widget.height,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              width: double.infinity,
              height: widget.height,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppTheme.slateSurface, AppTheme.obsidianslate],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Center(
                child: Icon(Icons.alt_route_rounded, color: AppTheme.skyAccent, size: 48),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final showVideo = _isReady && !_hasError && controller != null && controller.value.size.width > 0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: double.infinity,
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Fallback static banner shown until first video frame is ready
            _buildFallbackImage(),

            // Video layer fades in smoothly once initialized
            AnimatedOpacity(
              duration: const Duration(milliseconds: 350),
              opacity: showVideo ? 1.0 : 0.0,
              child: showVideo
                  ? FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: controller.value.size.width,
                        height: controller.value.size.height,
                        child: VideoPlayer(controller),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            // Multi-stop dark gradient scrim for crisp caption legibility
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.45, 1.0],
                    colors: [
                      AppTheme.obsidianslate.withValues(alpha: 0.14),
                      Colors.transparent,
                      AppTheme.obsidianslate.withValues(alpha: 0.88),
                    ],
                  ),
                ),
              ),
            ),

            // Subtle playback controls shown once video is playing
            if (showVideo)
              Positioned(
                top: 10,
                right: 10,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ControlPillButton(
                      icon: _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      tooltip: _isMuted ? 'Unmute video' : 'Mute video',
                      onTap: _toggleMute,
                    ),
                    const SizedBox(width: 6),
                    _ControlPillButton(
                      icon: _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      tooltip: _isPlaying ? 'Pause video' : 'Play video',
                      onTap: _togglePlayPause,
                    ),
                  ],
                ),
              ),

            // Bottom overlay caption
            const Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, color: AppTheme.skyAccent, size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'GPS-tracked fleet · Instant & Scheduled Deliveries',
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlPillButton extends StatelessWidget {
  const _ControlPillButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppTheme.obsidianslate.withValues(alpha: 0.65),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, color: Colors.white, size: 16),
          ),
        ),
      ),
    );
  }
}
