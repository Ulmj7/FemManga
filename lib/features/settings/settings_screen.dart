import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/local_state.dart';
import '../../core/widgets.dart';
import '../auth/auth_navigation.dart';
import '../profile/profile_navigation.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(localStateProvider);
    final session = ref.watch(authSessionProvider);
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(title, style: Theme.of(context).textTheme.titleLarge),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([
        store,
        session.changes,
        watchProfileChanges(ref),
      ]),
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Тохиргоо')),
        body: PageBody(
          children: [
            if (store.persistenceError != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(store.persistenceError!),
                ),
              ),
            heading('Мэдэгдэл'),
            const Text(
              'Зөвхөн төхөөрөмжийн сонголт. Push үйлчилгээ холбогдоогүй.',
            ),
            for (final entry in {
              'chapters': 'Шинэ бүлэг',
              'replies': 'Сэтгэгдлийн хариу',
              'downloads': 'Таталт дуусах',
            }.entries)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value),
                value: store.preferences[entry.key] ?? false,
                onChanged: (v) => store.preference(entry.key, v),
              ),
            heading('Таталт'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Зөвхөн Wi-Fi'),
              subtitle: const Text('Таталтын service холбогдох үед ашиглана.'),
              value: store.preferences['wifi'] ?? true,
              onChanged: (v) => store.preference('wifi', v),
            ),
            heading('Storage'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text('Image cache цэвэрлэх'),
              subtitle: Text(
                '${PaintingBinding.instance.imageCache.currentSizeBytes} B · санах ойн cache',
              ),
              onTap: () async {
                final confirm = await appSheet<bool>(
                  context,
                  Column(
                    children: [
                      const Text(
                        'Зургийн санах ойн cache-ийг цэвэрлэх үү? Татсан бүлэг, уншсан түүх болон номын сан хэвээр үлдэнэ.',
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Цэвэрлэх'),
                      ),
                    ],
                  ),
                );
                if (confirm == true && context.mounted) {
                  PaintingBinding.instance.imageCache.clear();
                  PaintingBinding.instance.imageCache.clearLiveImages();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Санах ойн image cache цэвэрлэгдлээ.'),
                    ),
                  );
                }
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Offline бүлгүүд'),
              subtitle: Text(
                '${store.offlineChapters.length} бүлэг · app-тай нийлүүлсэн local asset',
              ),
            ),
            heading('Харагдац'),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.dark_mode_outlined),
              title: Text('Dark'),
              subtitle: Text(
                'Light / System загвар энэ хувилбарт бэлэн болоогүй.',
              ),
              trailing: Icon(Icons.check),
            ),
            heading('Тухай'),
            FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Doll’s Manga'),
                subtitle: Text(
                  snapshot.hasData
                      ? '${snapshot.data!.version} (${snapshot.data!.buildNumber}) · UI prototype'
                      : 'Хувилбарын мэдээлэл ачаалагдаагүй',
                ),
              ),
            ),
            heading('Бүртгэл'),
            const AccountDetailsPanel(),
            const AccountBookmarksPanel(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text(
                ref.read(accountControllerProvider)?.data?.identity.name ??
                    session.user?.name ??
                    'Миний бүртгэл',
              ),
              subtitle: session.user == null ? null : Text(session.user!.email),
            ),
            OutlinedButton.icon(
              key: const ValueKey('settings-sign-out'),
              onPressed: session.loggingOut
                  ? null
                  : () => AuthNavigation.signOut(context, ref),
              icon: session.loggingOut
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout_rounded, size: 18),
              label: Text(session.loggingOut ? 'Гарч байна…' : 'Гарах'),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
