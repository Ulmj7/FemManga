import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../core/catalog.dart';
import '../../../core/media/media_player.dart';
import '../../../core/widgets.dart';
import '../../../core/theme/manga_detail_theme.dart';

class FeaturedVideoCard extends StatefulWidget {
  const FeaturedVideoCard({
    super.key,
    required this.video,
    required this.palette,
  });

  final ExternalVideoPreview video;
  final MangaDetailPalette palette;

  @override
  State<FeaturedVideoCard> createState() => _FeaturedVideoCardState();
}

class _FeaturedVideoCardState extends State<FeaturedVideoCard> {
  YoutubePlayerController? _controller;
  StreamSubscription<YoutubePlayerValue>? _subscription;

  String? get _videoId =>
      YoutubePlayerController.convertUrlToId(widget.video.url);

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) {
      MediaFocus.unregister(controller);
      _subscription?.cancel();
      controller.close();
    }
    super.dispose();
  }

  void _startInline() {
    final id = _videoId;
    if (id == null || id.isEmpty) {
      _openExternal();
      return;
    }
    MediaFocus.pauseAll();
    final controller = YoutubePlayerController.fromVideoId(
      videoId: id,
      autoPlay: false,
      params: const YoutubePlayerParams(mute: false, enableCaption: true),
    );
    MediaFocus.register(controller, () => controller.pauseVideo());
    _subscription = controller.listen((value) {
      if (value.playerState == PlayerState.playing) {
        MediaFocus.acquire(controller);
      }
    });
    setState(() => _controller = controller);
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(widget.video.url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) {
      _showFailure();
      return;
    }
    MediaFocus.pauseAll();
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          mounted) {
        _showFailure();
      }
    } catch (_) {
      if (mounted) _showFailure();
    }
  }

  void _showFailure() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('YouTube холбоос нээгдсэнгүй.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: YoutubePlayer(
          controller: controller,
          aspectRatio: 16 / 9,
          backgroundColor: Colors.black,
        ),
      );
    }

    return Semantics(
      button: true,
      label: '${widget.video.title} тоглуулах',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _videoId == null ? _openExternal : _startInline,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MediaImage(widget.video.thumbnail, fit: BoxFit.cover),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x08000000), Color(0x7A000000)],
                    ),
                  ),
                ),
                Center(
                  child: Container(
                    width: 60,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE62117),
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: const [
                        BoxShadow(color: Color(0x55000000), blurRadius: 14),
                      ],
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 34,
                      color: Colors.white,
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 72,
                  bottom: 11,
                  child: Text(
                    widget.video.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                    ),
                  ),
                ),
                if (widget.video.duration case final duration?)
                  Positioned(
                    right: 9,
                    bottom: 9,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        duration,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
