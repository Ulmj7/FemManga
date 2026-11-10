import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

export 'avatar_decorations/avatar_decorations.dart';

class ProfileCover extends StatelessWidget {
  const ProfileCover({super.key, required this.assetPath});

  /// The uploaded background image; null shows the plain default colour.
  final String? assetPath;

  @override
  Widget build(BuildContext context) {
    final path = assetPath;
    if (path == null) return const ColoredBox(color: AppColors.surface);
    return _image(path);
  }

  Widget _image(String assetPath) => Stack(
    fit: StackFit.expand,
    children: [
      Image(
        image: assetPath.startsWith('data:')
            ? MemoryImage(base64Decode(assetPath.split(',').last))
            : assetPath.startsWith('assets/')
            ? AssetImage(assetPath)
            : FileImage(File(assetPath)),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF3B2235), Color(0xFF17161D)],
            ),
          ),
        ),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x18000000), Color(0xA0000000)],
          ),
        ),
      ),
    ],
  );
}
