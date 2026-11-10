import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog_loader.dart';
import '../../core/network/api_failure.dart';
import '../../core/widgets/catalog_load_state.dart';
import 'reader_routes.dart';

class ReaderNumberScreen extends ConsumerStatefulWidget {
  const ReaderNumberScreen({
    super.key,
    required this.seriesId,
    required this.number,
    this.returnTo,
  });
  final String seriesId, number;
  final String? returnTo;
  @override
  ConsumerState<ReaderNumberScreen> createState() => _ReaderNumberScreenState();
}

class _ReaderNumberScreenState extends ConsumerState<ReaderNumberScreen> {
  bool _redirecting = false;
  @override
  Widget build(BuildContext context) {
    final number = num.tryParse(widget.number);
    final loader = ref.watch(catalogLoaderProvider);
    if (number == null || !number.isFinite || number < 0 || loader == null) {
      return CatalogLoadState(
        error: const ApiFailure('Бүлгийн дугаар буруу байна.'),
      );
    }
    final location = (seriesId: widget.seriesId, number: number);
    final result = ref.watch(remoteEpisodeNumberProvider(location));
    if (result.hasError) {
      return CatalogLoadState(
        error: result.error,
        onRetry: () {
          loader.retryEpisodeNumber(widget.seriesId, number);
          ref.invalidate(remoteEpisodeNumberProvider(location));
        },
      );
    }
    final manga = result.asData?.value;
    final chapter = manga?.chapters
        .where((c) => c.number == number)
        .firstOrNull;
    if (chapter != null && !_redirecting) {
      _redirecting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.replace(
            ReaderRoutes.location(
              widget.seriesId,
              chapter.id,
              returnTo: widget.returnTo,
            ),
          );
        }
      });
    }
    return const CatalogLoadState();
  }
}
