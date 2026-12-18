import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/profile_cosmetic_prices.dart';
import '../application/profile_controller.dart';
import '../application/account_controller.dart';
import '../application/profile_view.dart';
import '../domain/profile_cosmetic.dart';
import 'frame/profile_frame_view.dart';
import 'frame/profile_section.dart';
import 'studio/cosmetic_picker.dart';
import 'studio/profile_details_form.dart';
import 'studio/profile_preview.dart';

Future<void> showProfileStudio(
  BuildContext context, {
  required ProfileController controller,
  required ProfileView view,
  required Future<String?> Function() onPickAvatar,
  required Future<String?> Function() onPickCover,
  String? recoveredAvatarPath,
  String? recoveredCoverPath,
  Future<ProfileUserState> Function(ProfileUserState draft)? onCommitDraft,
}) => Navigator.of(context, rootNavigator: true).push<void>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ProfileStudio(
      controller: controller,
      view: view,
      onPickAvatar: onPickAvatar,
      onPickCover: onPickCover,
      recoveredAvatarPath: recoveredAvatarPath,
      recoveredCoverPath: recoveredCoverPath,
      onCommitDraft: onCommitDraft,
    ),
  ),
);

/// Owns an in-memory edit session; only Apply reaches the saved controller.
class ProfileStudio extends ConsumerStatefulWidget {
  const ProfileStudio({
    super.key,
    required this.controller,
    required this.view,
    required this.onPickAvatar,
    required this.onPickCover,
    this.recoveredAvatarPath,
    this.recoveredCoverPath,
    this.onCommitDraft,
  });

  final ProfileController controller;
  final ProfileView view;
  final Future<String?> Function() onPickAvatar;
  final Future<String?> Function() onPickCover;
  final String? recoveredAvatarPath;
  final String? recoveredCoverPath;
  final Future<ProfileUserState> Function(ProfileUserState draft)?
  onCommitDraft;

  @override
  ConsumerState<ProfileStudio> createState() => _ProfileStudioState();
}

class _ProfileStudioState extends ConsumerState<ProfileStudio> {
  final _formKey = GlobalKey<FormState>();
  late final ProfileUserState _original;
  late ProfileUserState _draft;
  var _category = ProfileCosmeticType.avatarDecoration;
  var _details = false;
  var _pickingImage = false;
  var _saving = false;
  var _priceChanged = false;
  var _effectReplay = 0;
  var _formRevision = 0;

  ProfileUserState get _saved => widget.controller.stateFor(
    widget.view.userId,
    initialCoins: widget.view.profile?.coins ?? 0,
    initialLoadout:
        widget.view.profile?.initialLoadout ?? const ProfileLoadout(),
  );

  @override
  void initState() {
    super.initState();
    final view = widget.view;
    _original = _saved.copyWith(
      name: view.name,
      nickname: view.nickname ?? '',
      bio: view.bio ?? '',
      avatarPath: view.avatarPath,
      coverPath: view.coverPath,
      presence: view.presence,
      frame: view.frame,
    );
    _draft = _original.copyWith(
      avatarPath: widget.recoveredAvatarPath,
      coverPath: widget.recoveredCoverPath,
    );
  }

  bool get _changed =>
      ProfileCosmeticType.values.any(
        (type) => _draft.loadout.idFor(type) != _original.loadout.idFor(type),
      ) ||
      _draft.name != _original.name ||
      _draft.nickname != _original.nickname ||
      _draft.bio != _original.bio ||
      _draft.avatarPath != _original.avatarPath ||
      _draft.coverPath != _original.coverPath;

  ProfileView _preview(ProfileUserState saved) => ProfileView.resolve(
    userId: widget.view.userId,
    isMe: widget.view.isMe,
    accountName: widget.view.name,
    accountBio: widget.view.bio,
    accountAvatarPath: widget.view.avatarPath,
    accountMemberSince: widget.view.memberSince,
    isOnline: widget.view.presence == ProfilePresence.active,
    profile: widget.view.profile,
    state: _draft.copyWith(coins: saved.coins),
  );

  Future<void> _pickImage(bool cover) async {
    setState(() => _pickingImage = true);
    try {
      final path = await (cover ? widget.onPickCover() : widget.onPickAvatar());
      if (!mounted || path == null) return;
      setState(() {
        _draft = cover
            ? _draft.copyWith(coverPath: path)
            : _draft.copyWith(avatarPath: path);
      });
    } catch (_) {
      if (mounted) _message('Зураг сонгоход алдаа гарлаа.');
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  List<ProfileCosmetic> _priced(
    List<ProfileCosmetic> catalog,
    Map<String, int> prices,
  ) => [
    for (final item in catalog)
      if (prices[item.id] case final price?)
        ProfileCosmetic(
          id: item.id,
          type: item.type,
          name: item.name,
          description: item.description,
          price: price,
        )
      else
        item,
  ];

  Future<void> _apply(List<ProfileCosmetic> catalog) async {
    if (_saving) return;
    if (_draft.name?.trim().isEmpty ?? true) {
      setState(() => _details = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _formKey.currentState?.validate();
      });
      return;
    }
    final proposed = _draft;
    final unowned = proposed.loadout.equippedIds.where(
      (id) => !_saved.owns(id) && !id.endsWith('.none'),
    );
    if (ref.read(profileCosmeticClientProvider) != null && unowned.isNotEmpty) {
      setState(() {
        _saving = true;
        _priceChanged = false;
      });
      try {
        final newest = await ref.refresh(profileCosmeticPricesProvider.future);
        if (!mounted || !identical(proposed, _draft)) return;
        final displayed = {for (final item in catalog) item.id: item.price};
        if (unowned.any((id) => newest[id] != displayed[id])) {
          setState(() => _priceChanged = true);
          return;
        }
      } catch (error) {
        if (mounted) _message(ApiFailure.from(error).message);
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    if (widget.onCommitDraft != null) {
      final name = _draft.name?.trim() ?? '';
      if (name.runes.length < 2 || name.runes.length > 50) {
        _message('Нэр 2–50 тэмдэгттэй байна.');
        return;
      }
      setState(() => _saving = true);
      try {
        _draft = await widget.onCommitDraft!(_draft);
      } catch (error) {
        if (mounted) _message(ApiFailure.from(error).message);
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      if (!mounted) return;
    }
    final result = widget.controller.applyCustomization(
      userId: widget.view.userId,
      draft: _draft,
      catalog: catalog,
      initialCoins: widget.view.profile?.coins ?? 0,
      initialLoadout:
          widget.view.profile?.initialLoadout ?? const ProfileLoadout(),
    );
    switch (result) {
      case CosmeticActionResult.purchased:
      case CosmeticActionResult.equipped:
        Navigator.pop(context);
      case CosmeticActionResult.insufficientCoins:
        _message('COIN хүрэлцэхгүй байна.');
      case CosmeticActionResult.invalidSelection:
        _message('Өөрчлөлтийг хадгалах боломжгүй байна.');
    }
  }

  void _expand(ProfileView view) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Урьдчилан харах')),
        body: RepaintBoundary(
          child: ProfileFrameView(
            view: view,
            actions: const ProfileFrameActions(),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    ref.watch(accountEpochProvider);
    final account = ref.watch(accountControllerProvider);
    if (widget.onCommitDraft != null &&
        account != null &&
        account.userId != widget.view.userId) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Нэвтрэх төлөв өөрчлөгдсөн. Профайлаа дахин нээнэ үү.'),
          ),
        ),
      );
    }
    final baseCatalog = ref.watch(profileRepositoryProvider).cosmetics();
    final prices =
        ref.watch(profileCosmeticPriceEventsProvider).value ??
        ref.watch(profileCosmeticPricesProvider).value ??
        const <String, int>{};
    final catalog = _priced(baseCatalog, prices);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final saved = _saved;
        final view = _preview(saved);
        final cost = saved.costToEquip(_draft.loadout, catalog);
        final affordable = cost != null && saved.coins >= cost;
        final preview = ProfilePreview(
          view: view,
          effectReplay: _effectReplay,
          onReplay: () => setState(() => _effectReplay++),
          onExpand: () => _expand(view),
        );
        Widget picker({bool expanded = false}) => CosmeticPicker(
          catalog: catalog,
          state: saved,
          loadout: _draft.loadout,
          category: _category,
          expanded: expanded,
          onCategoryChanged: (value) => setState(() => _category = value),
          onSelected: (item) => setState(() {
            _priceChanged = false;
            _draft = _draft.copyWith(loadout: _draft.loadout.equip(item));
          }),
        );
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              key: const ValueKey('profile-sheet-close-button'),
              tooltip: 'Хаах',
              onPressed: _saving ? null : () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
            title: const Text(
              'Профайл студио',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  '${saved.coins} COIN',
                  key: const ValueKey('profile-studio-coin-balance'),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.goldLight,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('Чимэглэл')),
                        ButtonSegment(value: true, label: Text('Мэдээлэл')),
                      ],
                      selected: {_details},
                      onSelectionChanged: (value) {
                        FocusManager.instance.primaryFocus?.unfocus();
                        setState(() => _details = value.single);
                      },
                    ),
                  ),
                ),
                Expanded(
                  child: _details
                      ? Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: ProfileDetailsForm(
                              nameMinimum: widget.onCommitDraft == null ? 1 : 2,
                              nameMaximum: widget.onCommitDraft == null
                                  ? 80
                                  : 50,
                              enabled: !_saving,
                              key: ValueKey(_formRevision),
                              formKey: _formKey,
                              draft: _draft,
                              onChanged: (value) =>
                                  setState(() => _draft = value),
                              onPickAvatar: _pickingImage || _saving
                                  ? null
                                  : () => _pickImage(false),
                              onPickCover: _pickingImage || _saving
                                  ? null
                                  : () => _pickImage(true),
                            ),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final largeText =
                                MediaQuery.textScalerOf(context).scale(14) > 22;
                            if (constraints.maxWidth >= 720 ||
                                (constraints.maxWidth >= 600 &&
                                    constraints.maxHeight < 450)) {
                              return Row(
                                children: [
                                  Expanded(child: preview),
                                  SizedBox(
                                    width: largeText ? 360 : 320,
                                    child: picker(expanded: true),
                                  ),
                                ],
                              );
                            }
                            if (largeText || constraints.maxHeight < 430) {
                              return Column(
                                children: [
                                  TextButton.icon(
                                    key: const ValueKey(
                                      'profile-preview-expand',
                                    ),
                                    onPressed: () => _expand(view),
                                    icon: const Icon(
                                      Icons.open_in_full_rounded,
                                    ),
                                    label: const Text('Профайл харах'),
                                  ),
                                  Expanded(child: picker(expanded: true)),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                Expanded(child: preview),
                                picker(),
                              ],
                            );
                          },
                        ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(
                      top: BorderSide(color: AppColors.fieldBorder),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_priceChanged)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Үнэ өөрчлөгдлөө. Шинэ үнийг шалгана уу.',
                          ),
                        ),
                      Row(
                        children: [
                          TextButton(
                            key: const ValueKey('profile-studio-reset'),
                            onPressed: _changed && !_pickingImage && !_saving
                                ? () => setState(() {
                                    _draft = _original;
                                    _priceChanged = false;
                                    _formRevision++;
                                    _effectReplay++;
                                  })
                                : null,
                            child: const Text('Буцаах'),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              key: const ValueKey('profile-studio-apply'),
                              onPressed:
                                  _changed &&
                                      affordable &&
                                      !_pickingImage &&
                                      !_saving
                                  ? () => _apply(catalog)
                                  : null,
                              child: _pickingImage || _saving
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      cost == null
                                          ? 'Боломжгүй'
                                          : !affordable
                                          ? 'COIN хүрэлцэхгүй'
                                          : cost > 0
                                          ? 'Авах · $cost COIN'
                                          : 'Хадгалах',
                                      textAlign: TextAlign.center,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
