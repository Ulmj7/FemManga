import 'package:flutter/material.dart';

import '../../../../core/network/api_failure.dart';
import '../../../../core/widgets.dart';

/// Chat is loading.
class ChatLoadingView extends StatelessWidget {
  const ChatLoadingView({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      liveRegion: true,
      label: 'Чат ачаалж байна',
      child: const CircularProgressIndicator(),
    ),
  );
}

/// Why a chat request failed, in the server's own words, with a way to try
/// again. The API documents 403 as "no Premium or staff access" and 503 as
/// chat switched off, so those two are told apart from a lost connection.
class ChatFailureView extends StatelessWidget {
  const ChatFailureView(this.failure, {super.key, this.onRetry});

  final ApiFailure failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final (icon, title) = switch (failure.statusCode) {
      401 => (Icons.lock_outline, 'Дахин нэвтэрнэ үү'),
      403 => (Icons.lock_outline, 'Захиалагчдад нээлттэй'),
      404 => (Icons.groups_outlined, 'Коммунити олдсонгүй'),
      429 => (Icons.hourglass_empty, 'Түр хүлээнэ үү'),
      503 => (Icons.chat_bubble_outline, 'Чат түр хаалттай'),
      _ => (Icons.cloud_off_rounded, 'Чат ачаалж чадсангүй'),
    };
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          title,
          failure.message,
          icon: icon,
          action: onRetry == null
              ? null
              : OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Дахин оролдох'),
                ),
        ),
      ),
    );
  }
}
