import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';
import '../utils/constants.dart';

// ─── Main VideoCard (LiquidPlayer-style, ported from EcchiZone) ───────────────

class VideoCard extends StatefulWidget {
  final String? videoUrl;
  final String? title;
  final String? thumbnail;
  final List<Map<String, String>> qualities;
  final int selectedQualityIndex;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final void Function(int)? onQualityChanged;
  final bool hasPrev;
  final bool hasNext;
  final bool isFullscreen;
  final VoidCallback? onFullscreen;

  const VideoCard({
    super.key,
    this.videoUrl,
    this.title,
    this.thumbnail,
    this.qualities = const [],
    this.selectedQualityIndex = 0,
    this.onPrev,
    this.onNext,
    this.onQualityChanged,
    this.hasPrev = false,
    this.hasNext = false,
    this.isFullscreen = false,
    this.onFullscreen,
  });

  @override
  State<VideoCard> createState() => VideoCardState();
}

class VideoCardState extends State<VideoCard>
    with SingleTickerProviderStateMixin {
  VideoPlayerController? _ctrl;
  bool _isInitialized = false;
  bool _hasError = false;

  // Controls visibility
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  Timer? _hideTimer;

  // Seek ripples + accumulation (YouTube-style "+10s" / "-10s")
  bool _showLeftRipple = false;
  bool _showRightRipple = false;
  int _leftSeekCount = 0;
  int _rightSeekCount = 0;
  Timer? _leftSeekResetTimer;
  Timer? _rightSeekResetTimer;

  // Gestures (brightness left / volume right) — horizontal drag
  double _brightness = 0.5;
  double _volume = 0.5;
  bool _showGestureUI = false;
  String _gestureType = ''; // 'brightness' or 'volume'
  double _gestureValue = 0.0;
  Timer? _gestureHideTimer;
  double _gestureAccumDelta = 0.0;
  bool _gestureActive = false;

  // Lock
  bool _locked = false;
  bool _showUnlockBtn = false;
  Timer? _unlockBtnTimer;

  // Quality panel (fullscreen sidebar)
  bool _showQualityPanel = false;

  bool get _isFullscreen => widget.isFullscreen;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
      value: 1.0,
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeInOut);
    _autoHide();
    _initGestures();
    if (widget.videoUrl != null && widget.videoUrl!.isNotEmpty) {
      _initPlayer(widget.videoUrl!);
    }
  }

  Future<void> _initGestures() async {
    try { _brightness = await ScreenBrightness().application; } catch (_) {}
    try { _volume = await VolumeController.instance.getVolume(); } catch (_) {}
  }

  @override
  void didUpdateWidget(VideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl && widget.videoUrl != null) {
      _initPlayer(widget.videoUrl!);
    }
    if (!widget.isFullscreen && _showQualityPanel) {
      _showQualityPanel = false;
    }
  }

  Future<void> _initPlayer(String url) async {
    if (url.isEmpty) return;
    setState(() { _isInitialized = false; _hasError = false; });
    await _ctrl?.dispose();
    final c = VideoPlayerController.networkUrl(
      Uri.parse(url),
      formatHint: url.contains('.m3u8') ? VideoFormat.hls : null,
      viewType: VideoViewType.platformView,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _ctrl = c;
    try {
      await c.initialize();
      if (!mounted) return;
      setState(() => _isInitialized = true);
      c.play();
      c.addListener(_onCtrlUpdate);
      _autoHide();
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  void _onCtrlUpdate() {
    if (!mounted || _ctrl == null) return;
    if (_ctrl!.value.isPlaying) {
      WakelockPlus.enable();
    } else {
      WakelockPlus.disable();
    }
    // Kalau sedang buffering, paksa controls tetap tampil.
    if (_ctrl!.value.isBuffering && _fadeCtrl.value < 1.0) {
      _fadeCtrl.forward();
    }
  }

  void resetPlayer() {
    if (_ctrl != null && _isInitialized) {
      _ctrl!.pause();
      _ctrl!.seekTo(Duration.zero);
      WakelockPlus.disable();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _gestureHideTimer?.cancel();
    _unlockBtnTimer?.cancel();
    _leftSeekResetTimer?.cancel();
    _rightSeekResetTimer?.cancel();
    _ctrl?.removeListener(_onCtrlUpdate);
    _ctrl?.dispose();
    _fadeCtrl.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  // ─── Controls visibility ──────────────────────────────────────────────────

  void _autoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      // Jangan pernah sembunyikan saat terkunci atau panel kualitas terbuka.
      if (_locked || _showQualityPanel) return;
      if (_ctrl != null && _ctrl!.value.isBuffering) {
        _autoHide();
        return;
      }
      // Hanya auto-hide saat sedang memutar.
      if (_ctrl != null && _ctrl!.value.isPlaying && _fadeCtrl.isCompleted) {
        _fadeCtrl.reverse();
      }
    });
  }

  void _showControls() {
    if (_locked) return;
    _fadeCtrl.forward();
    _autoHide();
  }

  void _toggleControls() {
    if (_locked) return;
    if (_fadeCtrl.isCompleted) {
      if (_ctrl != null && _ctrl!.value.isBuffering) return;
      _fadeCtrl.reverse();
      _hideTimer?.cancel();
    } else {
      _showControls();
    }
  }

  // ─── Playback ─────────────────────────────────────────────────────────────

  void _togglePlay() {
    if (_ctrl == null || !_isInitialized) return;
    _ctrl!.value.isPlaying ? _ctrl!.pause() : _ctrl!.play();
    _showControls();
    setState(() {});
  }

  Future<void> _seekForward() async {
    if (_ctrl == null) return;
    final wasPlaying = _ctrl!.value.isPlaying;
    await _ctrl!.seekTo(_ctrl!.value.position + const Duration(seconds: 5));
    if (wasPlaying && mounted) _ctrl!.play();
    setState(() => _showRightRipple = true);
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _showRightRipple = false);
    });
    _accumulateSeek(false);
    _showControls();
    HapticFeedback.lightImpact();
  }

  Future<void> _seekBackward() async {
    if (_ctrl == null) return;
    final wasPlaying = _ctrl!.value.isPlaying;
    final pos = _ctrl!.value.position - const Duration(seconds: 5);
    await _ctrl!.seekTo(pos < Duration.zero ? Duration.zero : pos);
    if (wasPlaying && mounted) _ctrl!.play();
    setState(() => _showLeftRipple = true);
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _showLeftRipple = false);
    });
    _accumulateSeek(true);
    _showControls();
    HapticFeedback.lightImpact();
  }

  void _togglePlaybackSpeed() {
    if (_ctrl == null) return;
    final current = _ctrl!.value.playbackSpeed;
    final double next = current == 1.0
        ? 1.25
        : current == 1.25
            ? 1.5
            : current == 1.5
                ? 2.0
                : 1.0;
    _ctrl!.setPlaybackSpeed(next);
    _showControls();
    setState(() {});
  }

  // ─── Lock ─────────────────────────────────────────────────────────────────

  void _toggleLock() {
    setState(() {
      _locked = !_locked;
      if (_locked) _showQualityPanel = false;
    });
    if (_locked) {
      _hideTimer?.cancel();
      _fadeCtrl.reverse();
      _showUnlockBtn = true;
      _unlockBtnTimer?.cancel();
      _unlockBtnTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showUnlockBtn = false);
      });
    } else {
      _unlockBtnTimer?.cancel();
      _showUnlockBtn = false;
      _showControls();
    }
  }

  void _toggleUnlockButton() {
    _unlockBtnTimer?.cancel();
    if (_showUnlockBtn) {
      setState(() => _showUnlockBtn = false);
    } else {
      setState(() => _showUnlockBtn = true);
      _unlockBtnTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showUnlockBtn = false);
      });
    }
  }

  // ─── Gestures (brightness / volume) — horizontal ──────────────────────────

  void _onHorizontalDragUpdate(DragUpdateDetails details, bool isLeft) {
    if (!_isFullscreen || _locked) return;
    final delta = details.primaryDelta ?? 0;

    // Dead zone 20px biar tidak kepicu tidak sengaja
    _gestureAccumDelta += delta;
    if (!_gestureActive) {
      if (_gestureAccumDelta.abs() < 20) return;
      _gestureActive = true;
    }

    // Geser ke kanan = naik, ke kiri = turun
    final change = delta / 300;

    _gestureHideTimer?.cancel();

    // Sembunyikan controls selama gesture
    if (_fadeCtrl.isCompleted) {
      _hideTimer?.cancel();
      _fadeCtrl.reverse();
    }

    setState(() {
      _showGestureUI = true;
      _gestureType = isLeft ? 'brightness' : 'volume';
      if (isLeft) {
        _brightness = (_brightness + change).clamp(0.0, 1.0);
        _gestureValue = _brightness;
        ScreenBrightness()
            .setApplicationScreenBrightness(_brightness)
            .catchError((_) {});
      } else {
        _volume = (_volume + change).clamp(0.0, 1.0);
        _gestureValue = _volume;
        VolumeController.instance.setVolume(_volume).catchError((_) {});
      }
    });
  }

  void _onHorizontalDragEnd() {
    _gestureAccumDelta = 0.0;
    _gestureActive = false;
    _gestureHideTimer?.cancel();
    _gestureHideTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _showGestureUI = false);
    });
  }

  // ─── Quality picker ───────────────────────────────────────────────────────

  void _openQualityPicker() {
    if (widget.qualities.length <= 1) return;
    _hideTimer?.cancel();
    if (widget.isFullscreen) {
      setState(() => _showQualityPanel = !_showQualityPanel);
      if (!_showQualityPanel) _autoHide();
    } else {
      _showQualitySheet();
    }
  }

  void _selectQuality(int i) {
    widget.onQualityChanged?.call(i);
    setState(() => _showQualityPanel = false);
    _autoHide();
  }

  void _showQualitySheet() {
    _hideTimer?.cancel();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0D0D12),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
                color: Colors.white24, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 14),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.hd_outlined,
                  color: Color(AppConstants.primaryColor), size: 18),
              SizedBox(width: 8),
              Text('Pilih Kualitas',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          ...List.generate(widget.qualities.length, (i) {
            final q = widget.qualities[i];
            final sel = i == widget.selectedQualityIndex;
            return ListTile(
              leading: Icon(
                  sel ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: sel
                      ? const Color(AppConstants.primaryColor)
                      : Colors.white38,
                  size: 20),
              title: Text(q['label'] ?? 'Auto',
                  style: TextStyle(
                    color: sel
                        ? const Color(AppConstants.primaryColor)
                        : Colors.white,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.normal,
                  )),
              onTap: () {
                widget.onQualityChanged?.call(i);
                Navigator.pop(context);
                _autoHide();
              },
            );
          }),
          const SizedBox(height: 16),
        ],
      ),
    ).then((_) => _autoHide());
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  String _fmt(Duration d) {
    if (d == Duration.zero) return '00:00';
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  // Seek accumulator untuk gaya YouTube "+10s" dll
  void _accumulateSeek(bool isLeft) {
    if (isLeft) {
      _leftSeekResetTimer?.cancel();
      setState(() => _leftSeekCount++);
      _leftSeekResetTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _leftSeekCount = 0);
      });
    } else {
      _rightSeekResetTimer?.cancel();
      setState(() => _rightSeekCount++);
      _rightSeekResetTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _rightSeekCount = 0);
      });
    }
  }

  // Plain icon button (target style — no background box).
  Widget _iconBtn(IconData icon,
      {VoidCallback? onTap, bool enabled = true, double? size}) {
    final s = size ?? (_isFullscreen ? 28.0 : 26.0);
    return GestureDetector(
      onTap: enabled ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Icon(
          icon,
          color: enabled ? Colors.white : Colors.white.withValues(alpha: 0.3),
          size: s,
          shadows: const [Shadow(color: Colors.black54, blurRadius: 8)],
        ),
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final ready = _isInitialized && _ctrl != null;

    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Video / thumbnail
          if (ready)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _ctrl!,
              builder: (_, v, __) {
                var ar = v.aspectRatio;
                final size = v.size;
                if (!ar.isFinite || ar < 0.2 || ar > 4) {
                  ar = (size.width > 32 && size.height > 32)
                      ? size.width / size.height
                      : 16 / 9;
                }
                return ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: ar,
                      child: VideoPlayer(_ctrl!),
                    ),
                  ),
                );
              },
            )
          else if (widget.thumbnail != null)
            Image.network(AppConstants.proxyImage(widget.thumbnail),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(color: Colors.black))
          else
            Container(color: Colors.black),

          // Gesture zones — horizontal drag (kiri brightness, kanan volume)
          if (ready && !_hasError)
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _toggleControls,
                    onDoubleTap: _seekBackward,
                    onHorizontalDragUpdate: (d) =>
                        _onHorizontalDragUpdate(d, true),
                    onHorizontalDragEnd: (_) => _onHorizontalDragEnd(),
                    onHorizontalDragCancel: _onHorizontalDragEnd,
                    behavior: HitTestBehavior.opaque,
                    child: const SizedBox.expand(),
                  ),
                ),
                SizedBox(
                  width: 100,
                  height: double.infinity,
                  child: GestureDetector(
                    onTap: _toggleControls,
                    onDoubleTap: _togglePlay,
                    behavior: HitTestBehavior.opaque,
                    child: const SizedBox.expand(),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: _toggleControls,
                    onDoubleTap: _seekForward,
                    onHorizontalDragUpdate: (d) =>
                        _onHorizontalDragUpdate(d, false),
                    onHorizontalDragEnd: (_) => _onHorizontalDragEnd(),
                    onHorizontalDragCancel: _onHorizontalDragEnd,
                    behavior: HitTestBehavior.opaque,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),

          // Loading
          if (!_isInitialized && !_hasError)
            const Center(
                child: CircularProgressIndicator(
                    color: Color(AppConstants.primaryColor), strokeWidth: 2.5)),

          // Error
          if (_hasError) _buildError(),

          // Seek ripples
          if (_showLeftRipple) _buildRipple(isLeft: true),
          if (_showRightRipple) _buildRipple(isLeft: false),

          // Gesture indicator (pill horizontal, di bawah title)
          if (_showGestureUI)
            Positioned(
              top: _isFullscreen ? 60 : 48,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(child: _buildGestureIndicator()),
              ),
            ),

          // Controls overlay
          if (ready && !_hasError)
            AnimatedBuilder(
              animation: _fadeCtrl,
              builder: (_, child) => FadeTransition(
                opacity: _fadeAnim,
                child:
                    IgnorePointer(ignoring: _fadeCtrl.value < 0.1, child: child!),
              ),
              child: RepaintBoundary(child: _buildOverlay()),
            ),

          // Thin progress bar when controls hidden
          if (ready && !_hasError)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: AnimatedBuilder(
                animation: _fadeCtrl,
                builder: (_, __) {
                  final opacity = (1.0 - _fadeCtrl.value).clamp(0.0, 1.0);
                  if (opacity == 0.0) return const SizedBox.shrink();
                  return Opacity(
                    opacity: opacity,
                    child: ValueListenableBuilder(
                      valueListenable: _ctrl!,
                      builder: (_, v, __) {
                        final p = v.duration.inMilliseconds > 0
                            ? v.position.inMilliseconds /
                                v.duration.inMilliseconds
                            : 0.0;
                        return _ThinProgressBar(progress: p.clamp(0.0, 1.0));
                      },
                    ),
                  );
                },
              ),
            ),

          // Quality sidebar (fullscreen)
          if (_isFullscreen) _buildQualitySidebar(),

          // Lock overlay (fullscreen only) — gaya YouTube
          if (_isFullscreen && _locked)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleUnlockButton,
                child: Center(
                  child: AnimatedOpacity(
                    opacity: _showUnlockBtn ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: IgnorePointer(
                      ignoring: !_showUnlockBtn,
                      child: GestureDetector(
                        onTap: _toggleLock,
                        behavior: HitTestBehavior.opaque,
                        child: const Padding(
                          padding: EdgeInsets.all(24),
                          child: Icon(
                            Icons.lock_rounded,
                            color: Colors.white,
                            size: 40,
                            shadows: [
                              Shadow(color: Colors.black87, blurRadius: 12)
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOverlay() {
    if (_ctrl == null) return const SizedBox.shrink();
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: _ctrl!,
      builder: (context, value, _) {
        final pos = value.position;
        final dur = value.duration;
        final progress = dur.inMilliseconds > 0
            ? pos.inMilliseconds / dur.inMilliseconds
            : 0.0;
        final hasQuality = widget.qualities.length > 1;

        return Stack(fit: StackFit.expand, children: [
          // Gradient scrim
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.5),
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.7),
                  ],
                  stops: const [0, 0.25, 0.55, 1],
                ),
              ),
            ),
          ),

          // ── Top bar: spacer + title pill + quality icon ──────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                _isFullscreen ? 20 : 10,
                _isFullscreen ? 16 : 8,
                _isFullscreen ? 20 : 10,
                0,
              ),
              child: Row(
                children: [
                  SizedBox(width: hasQuality ? 30 : 0),
                  Expanded(
                    child: Center(
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(widget.title),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 300),
                        builder: (_, opacity, child) =>
                            Opacity(opacity: opacity, child: child),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                              horizontal: _isFullscreen ? 14 : 10,
                              vertical: _isFullscreen ? 6 : 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Text(
                            widget.title ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: _isFullscreen ? 14 : 11,
                              fontWeight: FontWeight.w600,
                              shadows: const [
                                Shadow(color: Colors.black54, blurRadius: 8),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (hasQuality)
                    _iconBtn(Icons.hd_outlined, onTap: _openQualityPicker)
                  else
                    const SizedBox(width: 0),
                ],
              ),
            ),
          ),

          // ── Center play/pause (plain icon) ───────────────────────────
          Center(
            child: GestureDetector(
              onTap: _togglePlay,
              child: value.isBuffering
                  ? SizedBox(
                      width: _isFullscreen ? 48 : 36,
                      height: _isFullscreen ? 48 : 36,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: _isFullscreen ? 3 : 2.5,
                      ),
                    )
                  : Icon(
                      value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: _isFullscreen ? 64 : 48,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 16),
                      ],
                    ),
            ),
          ),

          // ── Bottom controls ──────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                _isFullscreen ? 20 : 10,
                0,
                _isFullscreen ? 20 : 10,
                _isFullscreen ? 20 : 8,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Progress bar
                  _VideoProgressBar(
                    progress: progress.clamp(0.0, 1.0),
                    buffered: value.buffered,
                    duration: dur,
                    onSeek: (v) {
                      _ctrl!.seekTo(Duration(
                          milliseconds: (v * dur.inMilliseconds).round()));
                      _showControls();
                    },
                  ),

                  SizedBox(height: _isFullscreen ? 2 : 0),

                  // Controls row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _iconBtn(Icons.skip_previous_rounded,
                          onTap: widget.onPrev, enabled: widget.hasPrev),
                      SizedBox(width: _isFullscreen ? 8 : 4),
                      _iconBtn(
                        value.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        onTap: _togglePlay,
                        size: _isFullscreen ? 32 : 24,
                      ),
                      SizedBox(width: _isFullscreen ? 8 : 4),
                      _iconBtn(Icons.skip_next_rounded,
                          onTap: widget.onNext, enabled: widget.hasNext),
                      SizedBox(width: _isFullscreen ? 12 : 6),
                      // Time
                      Text(
                        '${_fmt(pos)} / ${_fmt(dur)}',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: _isFullscreen ? 13 : 11,
                          fontWeight: FontWeight.w500,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 6),
                          ],
                        ),
                      ),
                      const Spacer(),
                      // Lock (fullscreen only)
                      if (_isFullscreen) ...[
                        _iconBtn(
                          _locked
                              ? Icons.lock_rounded
                              : Icons.lock_open_rounded,
                          onTap: _toggleLock,
                          size: 24,
                        ),
                        const SizedBox(width: 8),
                      ],
                      // Speed
                      GestureDetector(
                        onTap: _togglePlaybackSpeed,
                        child: Text(
                          value.playbackSpeed != 1.0
                              ? '${value.playbackSpeed.toString().replaceAll('.0', '')}x'
                              : '1x',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: _isFullscreen ? 14 : 12,
                            fontWeight: FontWeight.w700,
                            shadows: const [
                              Shadow(color: Colors.black54, blurRadius: 6),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(width: _isFullscreen ? 12 : 8),
                      // Fullscreen
                      _iconBtn(
                        _isFullscreen
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                        onTap: widget.onFullscreen ?? () {},
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ]);
      },
    );
  }

  Widget _buildError() {
    return Container(
      color: Colors.black,
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, color: Colors.white54, size: 48),
            SizedBox(height: 16),
            Text('Error loading video',
                style: TextStyle(color: Colors.white70, fontSize: 16)),
          ],
        ),
      ),
    );
  }

  // Indikator brightness/volume: pill horizontal di bawah title
  Widget _buildGestureIndicator() {
    final isBrightness = _gestureType == 'brightness';
    final icon = isBrightness
        ? (_gestureValue > 0.5
            ? Icons.brightness_high_rounded
            : Icons.brightness_low_rounded)
        : (_gestureValue > 0.5
            ? Icons.volume_up_rounded
            : (_gestureValue > 0
                ? Icons.volume_down_rounded
                : Icons.volume_off_rounded));

    final percent = (_gestureValue * 100).round();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          SizedBox(
            width: 110,
            height: 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(
                children: [
                  Container(color: Colors.white.withValues(alpha: 0.3)),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _gestureValue.clamp(0.0, 1.0),
                    child: Container(
                        color: const Color(AppConstants.primaryColor)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 38,
            child: Text(
              '$percent%',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRipple({required bool isLeft}) {
    final count = isLeft ? _leftSeekCount : _rightSeekCount;
    final secs = count * 5;
    final label = isLeft ? '- ${secs}s' : '+ ${secs}s';

    return Positioned(
      left: isLeft ? 0 : null,
      right: isLeft ? null : 0,
      top: 0,
      bottom: 0,
      width: MediaQuery.of(context).size.width * 0.42,
      child: TweenAnimationBuilder<double>(
        key: ValueKey('${isLeft}_$count'),
        tween: Tween(begin: 1.0, end: 0.0),
        duration: const Duration(milliseconds: 700),
        builder: (_, opacity, __) => Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment:
                  isLeft ? MainAxisAlignment.start : MainAxisAlignment.end,
              children: isLeft
                  ? [
                      const Icon(Icons.chevron_left_rounded,
                          color: Colors.white, size: 28),
                      const SizedBox(width: 2),
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 8),
                          ],
                        ),
                      ),
                    ]
                  : [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 8),
                          ],
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.chevron_right_rounded,
                          color: Colors.white, size: 28),
                    ],
            ),
          ),
        ),
      ),
    );
  }

  // Quality sidebar (fullscreen) — mirip episode sidebar EcchiZone
  Widget _buildQualitySidebar() {
    return Align(
      alignment: Alignment.centerRight,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
        width: _showQualityPanel ? 320 : 0,
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: const Color(0xFF0D0D12).withValues(alpha: 0.97),
          border: Border(
            left: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
        ),
        child: OverflowBox(
          minWidth: 320,
          maxWidth: 320,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 8, 12),
                child: Row(
                  children: [
                    const Icon(Icons.hd_outlined,
                        color: Color(AppConstants.primaryColor), size: 20),
                    const SizedBox(width: 8),
                    const Text('Kualitas',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w900)),
                    const Spacer(),
                    IconButton(
                      onPressed: () {
                        setState(() => _showQualityPanel = false);
                        _autoHide();
                      },
                      icon: const Icon(Icons.close_rounded,
                          color: Colors.white54, size: 20),
                      padding: const EdgeInsets.all(8),
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
              Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),

              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 2.8,
                      ),
                      itemCount: widget.qualities.length,
                      itemBuilder: (ctx, i) {
                        final sel = i == widget.selectedQualityIndex;
                        final label = widget.qualities[i]['label'] ?? 'Auto';
                        return GestureDetector(
                          onTap: () => _selectQuality(i),
                          child: Container(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: sel
                                  ? const Color(AppConstants.primaryColor)
                                  : Colors.white.withValues(alpha: 0.03),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: sel
                                    ? Colors.white.withValues(alpha: 0.24)
                                    : Colors.white.withValues(alpha: 0.05),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: sel
                                      ? const Color(AppConstants.primaryFgColor)
                                      : Colors.white70,
                                  fontSize: 12,
                                  fontWeight:
                                      sel ? FontWeight.w900 : FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Progress bar ─────────────────────────────────────────────────────────────

class _VideoProgressBar extends StatefulWidget {
  final double progress;
  final List<DurationRange> buffered;
  final Duration duration;
  final ValueChanged<double> onSeek;

  const _VideoProgressBar({
    required this.progress,
    required this.buffered,
    required this.duration,
    required this.onSeek,
  });

  @override
  State<_VideoProgressBar> createState() => _VideoProgressBarState();
}

class _VideoProgressBarState extends State<_VideoProgressBar> {
  bool _dragging = false;
  double _dragValue = 0.0;

  double get _displayProgress => _dragging ? _dragValue : widget.progress;

  void _handleDrag(double localX, double width) {
    final v = (localX / width).clamp(0.0, 1.0);
    setState(() {
      _dragging = true;
      _dragValue = v;
    });
  }

  void _handleDragEnd() {
    widget.onSeek(_dragValue);
    setState(() => _dragging = false);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (d) {
        final box = context.findRenderObject() as RenderBox;
        _handleDrag(d.localPosition.dx, box.size.width);
      },
      onHorizontalDragUpdate: (d) {
        final box = context.findRenderObject() as RenderBox;
        _handleDrag(d.localPosition.dx, box.size.width);
      },
      onHorizontalDragEnd: (_) => _handleDragEnd(),
      onTapDown: (d) {
        final box = context.findRenderObject() as RenderBox;
        final v = (d.localPosition.dx / box.size.width).clamp(0.0, 1.0);
        widget.onSeek(v);
      },
      child: SizedBox(
        height: 20,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final filled = width * _displayProgress;

            // Buffer
            double bufferWidth = 0;
            if (widget.buffered.isNotEmpty &&
                widget.duration.inMilliseconds > 0) {
              bufferWidth = (widget.buffered.last.end.inMilliseconds /
                          widget.duration.inMilliseconds)
                      .clamp(0.0, 1.0) *
                  width;
            }

            return Stack(
              alignment: Alignment.centerLeft,
              children: [
                // Track bg
                Container(
                  width: width,
                  height: _dragging ? 10 : 8,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                // Buffer
                if (bufferWidth > 0)
                  Container(
                    width: bufferWidth.clamp(0.0, width),
                    height: _dragging ? 10 : 8,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                // Filled
                Container(
                  width: filled.clamp(0.0, width),
                  height: _dragging ? 10 : 8,
                  decoration: BoxDecoration(
                    color: const Color(AppConstants.primaryColor),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                // Thumb
                if (_dragging)
                  Positioned(
                    left: (filled - 16).clamp(0.0, width - 32),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(AppConstants.primaryColor),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black38,
                              blurRadius: 10,
                              offset: Offset(0, 4))
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ─── Thin progress bar (controls hidden) ─────────────────────────────────────

class _ThinProgressBar extends StatelessWidget {
  final double progress;
  const _ThinProgressBar({required this.progress});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      return Stack(children: [
        Container(
            width: c.maxWidth,
            height: 3,
            color: Colors.white.withValues(alpha: 0.2)),
        Container(
            width: c.maxWidth * progress,
            height: 3,
            color: const Color(AppConstants.primaryColor)),
      ]);
    });
  }
}
