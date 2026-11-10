import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/profile_cosmetic.dart';
import '../profile_effects.dart';

class ProfileDetailsForm extends StatefulWidget {
  const ProfileDetailsForm({
    super.key,
    required this.formKey,
    required this.draft,
    required this.onChanged,
    required this.onPickAvatar,
    required this.onPickCover,
    this.nameMinimum = 1,
    this.nameMaximum = 80,
    this.enabled = true,
  });

  final int nameMinimum, nameMaximum;
  final bool enabled;
  final GlobalKey<FormState> formKey;
  final ProfileUserState draft;
  final ValueChanged<ProfileUserState> onChanged;
  final VoidCallback? onPickAvatar;
  final VoidCallback? onPickCover;

  @override
  State<ProfileDetailsForm> createState() => _ProfileDetailsFormState();
}

class _ProfileDetailsFormState extends State<ProfileDetailsForm> {
  late final _name = TextEditingController(text: widget.draft.name);
  late final _nickname = TextEditingController(text: widget.draft.nickname);
  late final _bio = TextEditingController(text: widget.draft.bio);

  @override
  void dispose() {
    _name.dispose();
    _nickname.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: widget.formKey,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _PhotoButton(
                key: const ValueKey('profile-avatar-upload'),
                label: 'Аватар',
                onPressed: widget.onPickAvatar,
                child: Center(
                  child: ProfileAvatarDecoration(
                    assetPath: widget.draft.avatarPath ?? '',
                    fallbackLabel: widget.draft.name ?? '',
                    decorationId: 'avatar.none',
                    size: 64,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _PhotoButton(
                key: const ValueKey('profile-cover-upload'),
                label: 'Арын зураг',
                onPressed: widget.onPickCover,
                child: ProfileCover(assetPath: widget.draft.coverPath),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        TextFormField(
          key: const ValueKey('profile-edit-name'),
          controller: _name,
          maxLength: widget.nameMaximum,
          enabled: widget.enabled,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Нэр'),
          onChanged: (value) =>
              widget.onChanged(widget.draft.copyWith(name: value)),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Нэрээ оруулна уу.'
              : value.trim().runes.length < widget.nameMinimum ||
                    value.trim().runes.length > widget.nameMaximum
              ? 'Нэрийн уртыг шалгана уу.'
              : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey('profile-edit-nickname'),
          controller: _nickname,
          maxLength: 24,
          enabled: widget.enabled,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Хоч нэр',
            prefixText: '@',
          ),
          onChanged: (value) =>
              widget.onChanged(widget.draft.copyWith(nickname: value)),
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey('profile-edit-bio'),
          controller: _bio,
          maxLength: 200,
          enabled: widget.enabled,
          minLines: 3,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Өөрийн тухай'),
          onChanged: (value) =>
              widget.onChanged(widget.draft.copyWith(bio: value)),
        ),
      ],
    ),
  );
}

class _PhotoButton extends StatelessWidget {
  const _PhotoButton({
    super.key,
    required this.label,
    required this.child,
    required this.onPressed,
  });

  final String label;
  final Widget child;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: AppColors.fieldBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onPressed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 108, child: ExcludeSemantics(child: child)),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 18,
                  color: AppColors.goldLight,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
