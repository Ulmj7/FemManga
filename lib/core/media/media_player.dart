import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:just_audio/just_audio.dart';
import 'package:url_launcher/url_launcher.dart';

import '../catalog.dart';
import '../widgets.dart';

/// Shared focus: acquiring a player always pauses the previous audio/video.
class MediaFocus {
  static int revision = 0;
  static final Map<Object, VoidCallback> _players = {};
  static void register(Object id, VoidCallback pause) => _players[id] = pause;
  static void unregister(Object id) => _players.remove(id);
  static void acquire(Object id) {
    for (final entry in _players.entries.toList()) {
      if (entry.key != id) entry.value();
    }
  }

  static void pauseAll() {
    revision++;
    for (final pause in _players.values.toList()) {
      pause();
    }
  }
}

class MediaNavigationObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    MediaFocus.pauseAll();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    MediaFocus.pauseAll();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    MediaFocus.pauseAll();
  }
}

class VideoSession {
  bool userPaused = false, muted = true;
  Duration position = Duration.zero;
}

class MediaPreview extends StatefulWidget {
  const MediaPreview({
    super.key,
    required this.media,
    this.autoplay = false,
    this.muted = true,
    this.session,
    this.onDoubleTap,
    this.overlayControls = false,
    this.looping = false,
    this.showMuteControl = true,
    this.showPlaybackProgress = false,
    this.playbackProgressOverlayBottom,
    this.playbackProgressOverlayHeight = 48,
  }) : assert(
         playbackProgressOverlayBottom == null ||
             playbackProgressOverlayBottom >= 0,
       ),
       assert(playbackProgressOverlayHeight >= 24);
  final MediaRef media;
  final bool autoplay, muted;
  final VideoSession? session;
  final VoidCallback? onDoubleTap;
  final bool overlayControls;
  final bool looping, showMuteControl;

  /// Shows a seekable progress row for initialized native video.
  final bool showPlaybackProgress;

  /// Places progress over the full video canvas instead of reserving height.
  /// Applies only with overlay controls; null keeps the standard progress row.
  final double? playbackProgressOverlayBottom;

  /// Height of the overlay row; embedded players retain their 48dp row.
  final double playbackProgressOverlayHeight;
  @override
  State<MediaPreview> createState() => MediaPreviewState();
}

class MediaPreviewState extends State<MediaPreview>
    with WidgetsBindingObserver {
  VideoPlayerController? controller;
  bool error = false;
  bool foreground = true;
  int _activityGeneration = 0;
  int _playRequest = 0;
  int? _scrubGeneration, _scrubRevision;
  VideoPlayerController? _scrubController;
  Future<void>? _scrubPause;
  double? _scrubPosition;
  bool _scrubWasPlaying = false;
  int? _pendingResumeGeneration, _pendingResumeRevision;
  VideoPlayerController? _readyController;
  late final session = widget.session ?? (VideoSession()..muted = widget.muted);
  bool get external {
    if (widget.media.asset) return false;
    final host = Uri.tryParse(widget.media.location)?.host ?? '';
    return host == 'youtu.be' ||
        host.endsWith('youtube.com') ||
        host.endsWith('tiktok.com');
  }

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    MediaFocus.register(this, pause);
    if (!external) initialize();
  }

  Future<void> initialize() async {
    final revision = MediaFocus.revision;
    final generation = _activityGeneration;
    final c = widget.media.asset
        ? VideoPlayerController.asset(widget.media.location)
        : VideoPlayerController.networkUrl(Uri.parse(widget.media.location));
    controller = c;
    try {
      await c.initialize();
      if (!mounted || controller != c) return;
      await c.setLooping(widget.looping);
      if (!mounted || controller != c) return;
      await c.setVolume(session.muted ? 0 : 1);
      if (!mounted || controller != c) return;
      if (session.position > Duration.zero) {
        final duration = c.value.duration;
        final restoredPosition =
            duration > Duration.zero && session.position > duration
            ? duration
            : session.position;
        await c.seekTo(restoredPosition);
      }
      if (!mounted || controller != c) return;
      _readyController = c;
      c.addListener(refresh);
      final pendingGeneration = _pendingResumeGeneration;
      final pendingRevision = _pendingResumeRevision;
      _pendingResumeGeneration = null;
      _pendingResumeRevision = null;
      final resumePending =
          pendingGeneration != null &&
          pendingRevision != null &&
          _canResume(c, pendingGeneration, pendingRevision);
      if (resumePending) {
        await _playSafely(c, pendingGeneration, pendingRevision);
      } else {
        await _playSafely(c, generation, revision);
      }
      if (mounted && controller == c) setState(() => error = false);
    } catch (_) {
      if (mounted && controller == c) {
        _readyController = null;
        _cancelScrub();
        setState(() => error = true);
      }
    }
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  bool _canResume(VideoPlayerController c, int generation, int revision) =>
      mounted &&
      controller == c &&
      _readyController == c &&
      c.value.isInitialized &&
      !c.value.hasError &&
      !error &&
      foreground &&
      widget.autoplay &&
      !session.userPaused &&
      generation == _activityGeneration &&
      revision == MediaFocus.revision &&
      ModalRoute.of(context)?.isCurrent != false &&
      !MediaQuery.disableAnimationsOf(context);

  Future<void> _playSafely(
    VideoPlayerController c,
    int generation,
    int revision, {
    bool userInitiated = false,
  }) async {
    bool allowed() => userInitiated
        ? _canSeek(c, generation, revision) && !error && !session.userPaused
        : _canResume(c, generation, revision);
    if (!allowed()) return;
    final request = ++_playRequest;
    try {
      // The controller rewinds internally before playing a finished video.
      // Rewind here so navigation or backgrounding can cancel before play.
      if (c.value.duration > Duration.zero &&
          c.value.position >= c.value.duration) {
        await c.seekTo(Duration.zero);
        if (!allowed()) return;
        session.position = Duration.zero;
      }
      if (!allowed()) return;
      MediaFocus.acquire(this);
      if (!allowed()) return;
      await c.play();
      if (request == _playRequest && !allowed()) await c.pause();
    } catch (_) {
      // Disposal and native play/seek completion can race with route changes.
    }
  }

  void _cancelScrub() {
    _activityGeneration++;
    _scrubController = null;
    _scrubPause = null;
    _scrubGeneration = null;
    _scrubRevision = null;
    _scrubPosition = null;
    _scrubWasPlaying = false;
    _pendingResumeGeneration = null;
    _pendingResumeRevision = null;
  }

  void pause() {
    final c = controller;
    if (c?.value.isInitialized == true) session.position = c!.value.position;
    _cancelScrub();
    c?.pause();
  }

  bool pauseForOverlay() {
    final playing = controller?.value.isPlaying ?? false;
    pause();
    return playing;
  }

  void resumeAfterOverlay(bool wasPlaying) {
    if (wasPlaying &&
        mounted &&
        foreground &&
        widget.autoplay &&
        !session.userPaused &&
        ModalRoute.of(context)?.isCurrent != false &&
        !MediaQuery.disableAnimationsOf(context)) {
      final c = controller;
      if (c == null || error || c.value.hasError) return;
      if (_readyController != c) {
        _pendingResumeGeneration = _activityGeneration;
        _pendingResumeRevision = MediaFocus.revision;
      } else if (_canResume(c, _activityGeneration, MediaFocus.revision)) {
        _playSafely(c, _activityGeneration, MediaFocus.revision);
      }
    }
  }

  void togglePlay() {
    final c = controller;
    if (c == null ||
        _readyController != c ||
        !foreground ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _cancelScrub();
    session.userPaused = c.value.isPlaying;
    if (c.value.isPlaying) {
      session.position = c.value.position;
      c.pause();
    } else {
      _playSafely(
        c,
        _activityGeneration,
        MediaFocus.revision,
        userInitiated: true,
      );
    }
  }

  void toggleMute() {
    session.muted = !session.muted;
    controller?.setVolume(session.muted ? 0 : 1);
    if (mounted) setState(() {});
  }

  void _startScrub(double value) {
    final c = controller;
    if (c == null ||
        _readyController != c ||
        !c.value.isInitialized ||
        c.value.hasError ||
        c.value.duration <= Duration.zero ||
        !foreground ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _cancelScrub();
    _scrubController = c;
    _scrubGeneration = _activityGeneration;
    _scrubRevision = MediaFocus.revision;
    _scrubWasPlaying = c.value.isPlaying;
    _scrubPause = c.pause();
    setState(() => _scrubPosition = value);
  }

  bool _canSeek(VideoPlayerController c, int generation, int revision) =>
      mounted &&
      controller == c &&
      _readyController == c &&
      c.value.isInitialized &&
      !c.value.hasError &&
      foreground &&
      generation == _activityGeneration &&
      revision == MediaFocus.revision &&
      ModalRoute.of(context)?.isCurrent != false;

  Future<void> _finishScrub(double value) async {
    final c = _scrubController;
    final generation = _scrubGeneration;
    final revision = _scrubRevision;
    final paused = _scrubPause;
    final wasPlaying = _scrubWasPlaying;
    if (c == null || generation == null || revision == null) return;
    // Clear the drag UI while preserving its generation until seek completes.
    setState(() {
      _scrubController = null;
      _scrubPause = null;
      _scrubPosition = null;
      _scrubGeneration = null;
      _scrubRevision = null;
      _scrubWasPlaying = false;
    });
    try {
      await paused;
      if (!_canSeek(c, generation, revision)) return;
      final target = Duration(
        milliseconds: value
            .clamp(0.0, c.value.duration.inMilliseconds.toDouble())
            .round(),
      );
      await c.seekTo(target);
      if (!_canSeek(c, generation, revision)) return;
      session.position = target;
      if (wasPlaying && _canResume(c, generation, revision)) {
        await _playSafely(c, generation, revision);
      }
    } catch (_) {
      // A native player can disappear during navigation or a retry.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (state != AppLifecycleState.resumed) pause();
  }

  @override
  void didUpdateWidget(MediaPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoplay && !widget.autoplay) pause();
    if (oldWidget.showPlaybackProgress && !widget.showPlaybackProgress) pause();
    if (oldWidget.media.asset != widget.media.asset ||
        oldWidget.media.location != widget.media.location) {
      pause();
      _readyController = null;
      final previous = controller;
      controller = null;
      previous?.removeListener(refresh);
      previous?.dispose();
      error = false;
      if (!external) initialize();
      return;
    }
    if (oldWidget.looping != widget.looping) {
      controller?.setLooping(widget.looping);
    }
  }

  @override
  void dispose() {
    _cancelScrub();
    _readyController = null;
    session.position = controller?.value.position ?? session.position;
    MediaFocus.unregister(this);
    WidgetsBinding.instance.removeObserver(this);
    controller?.removeListener(refresh);
    controller?.dispose();
    super.dispose();
  }

  Widget _constrainedStatus(Widget child) => widget.overlayControls
      ? Center(child: SingleChildScrollView(child: child))
      : child;

  String _playbackTime(double milliseconds) {
    final seconds = (milliseconds / 1000).floor();
    final minutes = seconds ~/ 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
  }

  Widget _playbackProgress(VideoPlayerController c) {
    final duration = c.value.duration.inMilliseconds.toDouble();
    final position =
        (_scrubPosition ?? c.value.position.inMilliseconds.toDouble())
            .clamp(0.0, duration)
            .toDouble();
    final time = '${_playbackTime(position)} / ${_playbackTime(duration)}';
    final dragging = _scrubPosition != null;
    final overlay =
        widget.overlayControls && widget.playbackProgressOverlayBottom != null;
    final backdrop = Theme.of(context).scaffoldBackgroundColor;
    final compact = overlay && widget.playbackProgressOverlayHeight < 48;
    return SizedBox(
      height: overlay ? widget.playbackProgressOverlayHeight : 48,
      child: Stack(
        children: [
          if (overlay)
            Positioned.fill(
              child: IgnorePointer(child: ColoredBox(color: backdrop)),
            ),
          Positioned.fill(
            child: Semantics(
              label: 'Видео явц',
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2,
                  padding: overlay
                      ? const EdgeInsets.symmetric(horizontal: 20)
                      : null,
                  trackShape: overlay
                      ? _BottomAlignedSliderTrackShape(dragging: dragging)
                      : null,
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: overlay
                      ? Colors.white.withValues(alpha: .18)
                      : Colors.white24,
                  thumbColor: Colors.white,
                  overlayColor: Colors.white12,
                  thumbShape: RoundSliderThumbShape(
                    enabledThumbRadius: dragging ? 5 : (overlay ? 0 : 3),
                  ),
                  overlayShape: RoundSliderOverlayShape(
                    overlayRadius: compact ? 10 : 18,
                  ),
                  showValueIndicator: ShowValueIndicator.never,
                ),
                child: Slider(
                  key: const ValueKey('video-playback-progress'),
                  value: position,
                  max: duration,
                  semanticFormatterCallback: (value) =>
                      '${_playbackTime(value)} / ${_playbackTime(duration)}',
                  onChangeStart: _startScrub,
                  onChanged: (value) {
                    if (_scrubController != c) return;
                    setState(() => _scrubPosition = value);
                  },
                  onChangeEnd: _finishScrub,
                ),
              ),
            ),
          ),
          if (dragging)
            Positioned(
              left: 16,
              right: 16,
              top: overlay ? 0 : null,
              bottom: overlay ? null : 0,
              height: compact ? 12 : 18,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      time,
                      key: const ValueKey('video-playback-time'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontFeatures: [FontFeature.tabularFigures()],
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

  @override
  Widget build(BuildContext context) {
    if (external) {
      return _constrainedStatus(
        OutlinedButton.icon(
          icon: const Icon(Icons.open_in_new),
          label: const Text('Видео · provider дээр нээх'),
          onPressed: () async {
            MediaFocus.pauseAll();
            final uri = Uri.tryParse(widget.media.location);
            if (uri == null || !['https', 'http'].contains(uri.scheme)) return;
            final messenger = ScaffoldMessenger.of(context);
            try {
              if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Холбоос нээгдсэнгүй.')),
                );
              }
            } catch (_) {
              messenger.showSnackBar(
                const SnackBar(content: Text('Холбоос нээгдсэнгүй.')),
              );
            }
          },
        ),
      );
    }
    final c = controller;
    if (error || c?.value.hasError == true) {
      return _constrainedStatus(
        EmptyState(
          'Видео ачаалсангүй',
          'Файл эсвэл сүлжээний холболтыг шалгана уу.',
          action: OutlinedButton(
            onPressed: () {
              pause();
              final previous = controller;
              _readyController = null;
              previous?.removeListener(refresh);
              setState(() {
                controller = null;
                error = false;
              });
              previous?.dispose();
              initialize();
            },
            child: const Text('Дахин оролдох'),
          ),
        ),
      );
    }
    if (c == null || !c.value.isInitialized) {
      return _constrainedStatus(
        const SizedBox(
          height: 160,
          child: Center(child: Text('Видео ачаалж байна…')),
        ),
      );
    }
    final video = GestureDetector(
      onTap: togglePlay,
      onDoubleTap: widget.onDoubleTap,
      child: AspectRatio(
        aspectRatio: c.value.aspectRatio,
        child: VideoPlayer(c),
      ),
    );
    final showProgress =
        widget.showPlaybackProgress &&
        _readyController == c &&
        c.value.duration > Duration.zero;
    if (widget.overlayControls) {
      final stage = Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                key: const ValueKey('video-picture'),
                width: c.value.size.width,
                height: c.value.size.height,
                child: video,
              ),
            ),
          ),
          if (!c.value.isPlaying)
            IgnorePointer(
              child: Icon(
                Icons.play_circle_outline,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          if (c.value.isBuffering)
            const Center(child: CircularProgressIndicator()),
          if (widget.showMuteControl)
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filledTonal(
                tooltip: c.value.volume == 0 ? 'Дууг нээх' : 'Дууг хаах',
                onPressed: toggleMute,
                icon: Icon(
                  c.value.volume == 0 ? Icons.volume_off : Icons.volume_up,
                ),
              ),
            ),
        ],
      );
      final progressBottom = widget.playbackProgressOverlayBottom;
      if (progressBottom != null) {
        return Stack(
          fit: StackFit.expand,
          children: [
            stage,
            if (showProgress)
              Positioned(
                left: 0,
                right: 0,
                bottom: progressBottom,
                child: _playbackProgress(c),
              ),
          ],
        );
      }
      if (!showProgress) return stage;
      return Column(
        children: [
          Expanded(child: stage),
          _playbackProgress(c),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        video,
        if (showProgress) _playbackProgress(c),
        if (c.value.isBuffering) const LinearProgressIndicator(),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            IconButton(
              tooltip: c.value.isPlaying ? 'Түр зогсоох' : 'Тоглуулах',
              icon: Icon(c.value.isPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: togglePlay,
            ),
            if (widget.showMuteControl)
              IconButton(
                tooltip: c.value.volume == 0 ? 'Дууг нээх' : 'Дууг хаах',
                icon: Icon(
                  c.value.volume == 0 ? Icons.volume_off : Icons.volume_up,
                ),
                onPressed: toggleMute,
              ),
          ],
        ),
      ],
    );
  }
}

/// Docks the visible track while keeping its target above navigation.
class _BottomAlignedSliderTrackShape extends RoundedRectSliderTrackShape {
  const _BottomAlignedSliderTrackShape({required this.dragging});

  final bool dragging;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final track = super.getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final bottomInset = dragging ? 5.0 : track.height / 2;
    return Rect.fromLTWH(
      track.left,
      offset.dy + parentBox.size.height - bottomInset - track.height / 2,
      track.width,
      track.height,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) => super.paint(
    context,
    offset,
    parentBox: parentBox,
    sliderTheme: sliderTheme,
    enableAnimation: enableAnimation,
    textDirection: textDirection,
    thumbCenter: thumbCenter,
    secondaryOffset: secondaryOffset,
    isDiscrete: isDiscrete,
    isEnabled: isEnabled,
    additionalActiveTrackHeight: 0,
  );
}

class ChapterAudio extends StatefulWidget {
  const ChapterAudio({super.key, required this.media, this.onPlayingChanged});
  final MediaRef media;

  /// True only while audio is ready, playing and audible.
  final ValueChanged<bool>? onPlayingChanged;
  @override
  State<ChapterAudio> createState() => _ChapterAudioState();
}

class _ChapterAudioState extends State<ChapterAudio>
    with WidgetsBindingObserver {
  final player = AudioPlayer();
  bool ready = false, error = false, muted = false;
  bool _reportedPlaying = false;
  StreamSubscription<PlayerState>? _playbackSubscription;
  void _reportPlayback() {
    final playing =
        ready &&
        !error &&
        !muted &&
        player.playing &&
        player.processingState == ProcessingState.ready;
    if (_reportedPlaying == playing) return;
    _reportedPlaying = playing;
    widget.onPlayingChanged?.call(playing);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MediaFocus.register(this, () => player.pause());
    _playbackSubscription = player.playerStateStream.listen((_) {
      if (mounted) _reportPlayback();
    });
    load();
  }

  Future<void> load() async {
    try {
      if (widget.media.asset) {
        await player.setAsset(widget.media.location);
      } else {
        await player.setUrl(widget.media.location);
      }
      if (mounted) {
        setState(() {
          ready = true;
          error = false;
        });
        _reportPlayback();
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = true);
        _reportPlayback();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) player.pause();
  }

  @override
  void dispose() {
    _playbackSubscription?.cancel();
    if (_reportedPlaying) widget.onPlayingChanged?.call(false);
    MediaFocus.unregister(this);
    WidgetsBinding.instance.removeObserver(this);
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => error
      ? TextButton(
          onPressed: load,
          child: const Text('Audio ачаалсангүй · Дахин оролдох'),
        )
      : StreamBuilder<PlayerState>(
          stream: player.playerStateStream,
          builder: (context, snapshot) => Column(
            children: [
              StreamBuilder<Duration>(
                stream: player.positionStream,
                builder: (context, snapshot) {
                  final duration = player.duration?.inMilliseconds ?? 0;
                  final position = (snapshot.data?.inMilliseconds ?? 0).clamp(
                    0,
                    duration,
                  );
                  return Column(
                    children: [
                      Slider(
                        label: 'Audio байрлал',
                        value: position.toDouble(),
                        max: duration > 0 ? duration.toDouble() : 1,
                        onChanged: ready && duration > 0
                            ? (v) =>
                                  player.seek(Duration(milliseconds: v.toInt()))
                            : null,
                      ),
                      Text(
                        '${Duration(milliseconds: position).toString().split('.').first} / ${player.duration?.toString().split('.').first ?? '—'}',
                      ),
                    ],
                  );
                },
              ),
              Wrap(
                children: [
                  IconButton(
                    tooltip: player.playing
                        ? 'Audio түр зогсоох'
                        : 'Audio тоглуулах',
                    onPressed: !ready
                        ? null
                        : () {
                            if (player.playing) {
                              player.pause();
                            } else {
                              MediaFocus.acquire(this);
                              player.play();
                            }
                          },
                    icon: Icon(player.playing ? Icons.pause : Icons.play_arrow),
                  ),
                  IconButton(
                    tooltip: 'Audio дуу',
                    onPressed: !ready
                        ? null
                        : () {
                            setState(() => muted = !muted);
                            player.setVolume(muted ? 0 : 1);
                            _reportPlayback();
                          },
                    icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
                  ),
                ],
              ),
            ],
          ),
        );
}
