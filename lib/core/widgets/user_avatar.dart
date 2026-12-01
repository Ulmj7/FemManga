import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Shared user avatar: asset, network or local image with an initials fallback and an
/// optional online dot. Feature-agnostic: takes only primitives.
class UserAvatar extends StatelessWidget {
  const UserAvatar(
    this.assetPath, {
    super.key,
    this.size = 48,
    this.isOnline = false,
    this.fallbackLabel = '?',
  });

  final String assetPath;
  final double size;
  final bool isOnline;
  final String fallbackLabel;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        ClipOval(
          child: assetPath.isEmpty
              ? _fallback()
              : Image(
                  image: _provider(assetPath),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _fallback(),
                ),
        ),
        if (isOnline)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * 0.28,
              height: size * 0.28,
              decoration: BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 2,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _fallback() => ColoredBox(
    color: AppColors.raised,
    child: Center(
      child: Text(
        fallbackLabel.isEmpty ? '?' : fallbackLabel.characters.first,
        style: TextStyle(
          color: AppColors.gold,
          fontSize: size * 0.4,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );

  ImageProvider _provider(String path) {
    if (path.startsWith('data:')) {
      return MemoryImage(base64Decode(path.split(',').last));
    }
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return NetworkImage(path);
    }
    if (path.startsWith('assets/')) return AssetImage(path);
    return FileImage(File(path));
  }
}
