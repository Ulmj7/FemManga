import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_wordmark.dart';
import '../../home/home_routes.dart';
import '../auth_routes.dart';

class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.children,
    this.description,
    this.titleSpacing = 28,
    this.showBackButton = true,
  });

  final String title;
  final List<Widget> children;
  final String? description;
  final double titleSpacing;
  final bool showBackButton;

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        GoRouterState.of(context).uri.path == AuthRoutes.login
            ? HomeRoutes.home
            : AuthRoutes.login,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: AppTheme.systemUiOverlayStyle,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top,
              child: const ColoredBox(color: AppColors.statusBar),
            ),
            SafeArea(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: AutofillGroup(
                      onDisposeAction: AutofillContextAction.cancel,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              if (showBackButton)
                                IconButton(
                                  onPressed: () => _goBack(context),
                                  tooltip: 'Буцах',
                                  color: AppColors.formSecondary,
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  icon: const Icon(Icons.arrow_back_rounded),
                                )
                              else
                                const SizedBox(width: 48),
                              const Expanded(
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: AppWordmark(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 48),
                            ],
                          ),
                          const SizedBox(height: 36),
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: AppColors.heading,
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                                letterSpacing: -0.6,
                              ),
                            ),
                          ),
                          if (description != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              description!,
                              style: const TextStyle(
                                color: AppColors.formSecondary,
                                fontSize: 15,
                                height: 1.5,
                              ),
                            ),
                          ],
                          SizedBox(height: titleSpacing),
                          ...children,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
