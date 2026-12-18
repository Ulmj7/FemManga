import 'package:flutter/material.dart';

import '../../../../core/widgets.dart';

/// Below the reader notes: an error with retry, or a "load more" button.
/// Renders nothing when neither applies.
class ReaderNotesFooter extends StatelessWidget {
  const ReaderNotesFooter({
    super.key,
    this.errorMessage,
    this.onRetry,
    this.onMore,
    this.loadingMore = false,
  });

  final String? errorMessage;
  final VoidCallback? onRetry, onMore;
  final bool loadingMore;

  @override
  Widget build(BuildContext context) {
    if (errorMessage case final message?) {
      return EmptyState(
        'Сэтгэгдэл ачаалж чадсангүй',
        message,
        icon: Icons.chat_bubble_outline_rounded,
        action: onRetry == null
            ? null
            : OutlinedButton(
                key: const ValueKey('home-comments-retry'),
                onPressed: onRetry,
                child: const Text('Дахин оролдох'),
              ),
      );
    }
    if (onMore == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          key: const ValueKey('home-comments-more'),
          onPressed: loadingMore ? null : onMore,
          child: Text(loadingMore ? 'Ачаалж байна…' : 'Цааш үзэх'),
        ),
      ),
    );
  }
}
