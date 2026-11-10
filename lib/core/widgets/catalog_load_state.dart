import 'package:flutter/material.dart';

import '../network/api_failure.dart';

class CatalogLoadState extends StatelessWidget {
  const CatalogLoadState({super.key, this.error, this.onRetry});
  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Манга')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: error == null
            ? Semantics(
                liveRegion: true,
                label: 'Контент ачаалж байна',
                child: CircularProgressIndicator(),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_rounded, size: 32),
                  const SizedBox(height: 16),
                  Text(
                    ApiFailure.from(error!).message,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  if (onRetry != null)
                    OutlinedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Дахин оролдох'),
                    ),
                ],
              ),
      ),
    ),
  );
}
