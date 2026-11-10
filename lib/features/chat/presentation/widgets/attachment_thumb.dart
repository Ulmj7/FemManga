import 'package:flutter/material.dart';

import '../../../../core/catalog.dart';
import '../../../../core/widgets.dart';
import '../../domain/chat_message.dart';

MediaRef _media(ChatAttachment attachment) =>
    MediaRef(attachment.path, asset: attachment.path.startsWith('assets/'));

/// A photo, or the poster of a video, that opens when tapped. Sized by its
/// parent unless [width] and [height] are given.
class AttachmentThumb extends StatelessWidget {
  const AttachmentThumb(
    this.attachment, {
    super.key,
    this.width,
    this.height,
    this.radius = 12,
  });

  final ChatAttachment attachment;
  final double? width, height;
  final double radius;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: attachment.isVideo ? 'Видео' : 'Зураг',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: () => _open(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              MediaImage(
                _media(attachment),
                fit: BoxFit.cover,
                cacheWidth: 400,
              ),
              if (attachment.isVideo)
                const Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0x99000000),
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 28,
                        color: Colors.white,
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

  void _open(BuildContext context) {
    if (attachment.isVideo) {
      // ponytail: no playback until a backend serves video files; the mock
      // only has a poster frame. Wire `video_player` here then.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Видео тоглуулах нь backend холбогдсоны дараа ажиллана.',
            ),
          ),
        );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
          ),
          body: InteractiveViewer(
            child: Center(child: MediaImage(_media(attachment))),
          ),
        ),
      ),
    );
  }
}
