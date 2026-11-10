import 'package:flutter/material.dart';

import '../../core/catalog.dart';

/// Explicit developer-only simulation. Never used by the download repository.
class DownloadStateGallery extends StatelessWidget {
  const DownloadStateGallery({super.key});
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final state in DownloadStatus.values)
        DownloadStatePreview(key: ValueKey(state), initial: state),
      for (final message in [
        'Багтаамж хүрэлцэхгүй. Storage хэсгээс шалгана уу.',
        'Wi-Fi хүлээж байна. Холболтоо шалгана уу.',
        'Файл дутуу эсвэл эвдэрсэн. Дахин татах шаардлагатай.',
      ])
        ListTile(
          leading: const Icon(Icons.error_outline),
          title: Text(message),
          subtitle: const Text('Зөвхөн алдааны preview'),
        ),
    ],
  );
}

class DownloadStatePreview extends StatefulWidget {
  const DownloadStatePreview({super.key, required this.initial});
  final DownloadStatus initial;
  @override
  State<DownloadStatePreview> createState() => _DownloadPreviewState();
}

class _DownloadPreviewState extends State<DownloadStatePreview> {
  late DownloadStatus status = widget.initial;
  bool cancelled = false;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            cancelled ? 'Цуцалсан · preview' : '${status.name} · preview',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text('Хэмжээ тодорхойгүй · бодит файл татахгүй'),
          if (!cancelled && status == DownloadStatus.downloading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(value: .45),
            ),
          Wrap(
            spacing: 8,
            children: [
              if (cancelled)
                TextButton(
                  onPressed: () => setState(() {
                    cancelled = false;
                    status = widget.initial;
                  }),
                  child: const Text('Preview сэргээх'),
                ),
              if (!cancelled && status == DownloadStatus.downloading)
                TextButton(
                  onPressed: () =>
                      setState(() => status = DownloadStatus.paused),
                  child: const Text('Түр зогсоох'),
                ),
              if (!cancelled &&
                  (status == DownloadStatus.paused ||
                      status == DownloadStatus.queued ||
                      status == DownloadStatus.failed))
                TextButton(
                  onPressed: () =>
                      setState(() => status = DownloadStatus.downloading),
                  child: Text(
                    status == DownloadStatus.failed
                        ? 'Дахин оролдох'
                        : 'Үргэлжлүүлэх',
                  ),
                ),
              if (!cancelled && status != DownloadStatus.completed)
                TextButton(
                  onPressed: () => setState(() => cancelled = true),
                  child: const Text('Цуцлах'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
