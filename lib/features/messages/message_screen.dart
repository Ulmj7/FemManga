import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

class MessageScreen extends StatelessWidget {
  const MessageScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(child: SizedBox.expand()),
  );
}
