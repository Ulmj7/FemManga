import 'package:flutter/material.dart';

import '../../core/widgets.dart';
import '../../core/comments/comment_sheet.dart';
import 'download_state_gallery.dart';

class DebugStatesScreen extends StatelessWidget {
  const DebugStatesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Debug · UI states')),
    body: PageBody(
      children: [
        const Text('Хөгжүүлэлтийн preview. Контент болон таталт үүсгэхгүй.'),
        const SizedBox(height: 24),
        const DownloadStateGallery(),
        const EmptyState('Хоосон төлөв', 'Контент нийлүүлээгүй.'),
        FilledButton(
          onPressed: () => accessSheet(context),
          child: const Text('Locked access'),
        ),
        OutlinedButton(
          onPressed: () => appSheet(
            context,
            const CommentSheet(target: 'debug:error', failSending: true),
          ),
          child: const Text('Comment error / retry'),
        ),
        const FilledButton(onPressed: null, child: Text('Disabled')),
      ],
    ),
  );
}
