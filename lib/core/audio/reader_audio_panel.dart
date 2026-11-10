import 'dart:async';

import 'package:flutter/material.dart';

import '../media/media_player.dart';
import 'audio_engine.dart';
import 'reader_audio_api.dart';
import 'reader_audio_service.dart';
import 'reader_audio_session.dart';

/// The controls for one chapter's audio, as served by the API.
///
/// Playback stops when this widget closes, as it did before the audio came
/// from the server. Other players are paused when this one starts, and it
/// pauses when the app leaves the foreground.
class ReaderAudioPanel extends StatefulWidget {
  const ReaderAudioPanel({
    super.key,
    required this.service,
    required this.episodeId,
    required this.audio,
    this.onPlayingChanged,
    this.engineFactory,
  });

  final ReaderAudioService service;
  final String episodeId;
  final ReaderAudio audio;

  /// True only while sound is actually coming out.
  final ValueChanged<bool>? onPlayingChanged;

  /// Test seam; the platform player by default.
  final AudioEngine Function()? engineFactory;

  @override
  State<ReaderAudioPanel> createState() => _ReaderAudioPanelState();
}

class _ReaderAudioPanelState extends State<ReaderAudioPanel>
    with WidgetsBindingObserver {
  late final ReaderAudioSession session;
  bool _reportedAudible = false;

  @override
  void initState() {
    super.initState();
    session = ReaderAudioSession(
      engine: (widget.engineFactory ?? JustAudioEngine.new)(),
      audio: widget.audio,
      refresh: () => widget.service.refresh(widget.episodeId),
      report: (event, ms) =>
          widget.service.report(widget.episodeId, event, durationMs: ms),
    )..addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    MediaFocus.register(this, session.pause);
    unawaited(session.start());
  }

  void _changed() {
    if (!mounted) return;
    final audible = session.audible;
    if (audible != _reportedAudible) {
      _reportedAudible = audible;
      widget.onPlayingChanged?.call(audible);
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) session.pause();
  }

  @override
  void dispose() {
    if (_reportedAudible) widget.onPlayingChanged?.call(false);
    MediaFocus.unregister(this);
    WidgetsBinding.instance.removeObserver(this);
    session
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  String _clock(Duration value) => value.toString().split('.').first;

  @override
  Widget build(BuildContext context) {
    if (session.status == AudioStatus.failed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            session.error ?? 'Дуу ачаалж чадсангүй.',
            key: const ValueKey('reader-audio-error'),
            textAlign: TextAlign.center,
          ),
          TextButton(
            key: const ValueKey('reader-audio-retry'),
            onPressed: () => unawaited(session.retry()),
            child: const Text('Audio ачаалсангүй · Дахин оролдох'),
          ),
        ],
      );
    }
    final ready = session.status == AudioStatus.ready;
    final total = session.duration?.inMilliseconds ?? 0;
    final at = session.position.inMilliseconds.clamp(0, total);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!ready)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(
              key: ValueKey('reader-audio-loading'),
            ),
          ),
        Slider(
          key: const ValueKey('reader-audio-slider'),
          label: 'Audio байрлал',
          value: at.toDouble(),
          max: total > 0 ? total.toDouble() : 1,
          onChanged: ready && total > 0
              ? (v) =>
                    unawaited(session.seek(Duration(milliseconds: v.toInt())))
              : null,
        ),
        Text(
          '${_clock(session.position)} / ${session.duration == null ? '—' : _clock(session.duration!)}',
        ),
        Wrap(
          children: [
            IconButton(
              key: const ValueKey('reader-audio-play'),
              tooltip: session.playing
                  ? 'Audio түр зогсоох'
                  : 'Audio тоглуулах',
              onPressed: !ready
                  ? null
                  : () {
                      if (!session.playing) MediaFocus.acquire(this);
                      unawaited(session.togglePlay());
                    },
              icon: Icon(session.playing ? Icons.pause : Icons.play_arrow),
            ),
            IconButton(
              key: const ValueKey('reader-audio-mute'),
              tooltip: 'Audio дуу',
              onPressed: !ready ? null : () => unawaited(session.toggleMute()),
              icon: Icon(session.muted ? Icons.volume_off : Icons.volume_up),
            ),
          ],
        ),
      ],
    );
  }
}
