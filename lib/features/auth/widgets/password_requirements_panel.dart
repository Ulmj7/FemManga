import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/password_policy.dart';

extension PasswordRequirementLabel on PasswordRequirement {
  String get label => switch (this) {
    PasswordRequirement.minLength =>
      '${PasswordRequirement.minimumLength}–${PasswordRequirement.maximumLength} тэмдэгт',
    PasswordRequirement.uppercase => 'Дор хаяж 1 том латин үсэг (A–Z)',
    PasswordRequirement.lowercase => 'Дор хаяж 1 жижиг латин үсэг (a–z)',
    PasswordRequirement.digit => 'Дор хаяж 1 тоо (0–9)',
    PasswordRequirement.special => 'Дор хаяж 1 тусгай тэмдэгт (!@#\$%&*)',
  };
}

/// Live checklist of [PasswordPolicy] shown under the password field.
class PasswordRequirementsPanel extends StatelessWidget {
  const PasswordRequirementsPanel({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('password-requirements'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Нууц үг дараах шаардлагыг хангана:',
            style: TextStyle(
              color: AppColors.heading,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          for (final requirement in PasswordPolicy.requirements)
            _RequirementRow(
              label: requirement.label,
              isMet: requirement.isMetBy(password),
            ),
        ],
      ),
    );
  }
}

class _RequirementRow extends StatelessWidget {
  const _RequirementRow({required this.label, required this.isMet});

  final String label;
  final bool isMet;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: ${isMet ? 'хангасан' : 'хангаагүй'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Icon(
              isMet ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              size: 16,
              color: isMet ? AppColors.success : AppColors.formSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: isMet ? AppColors.heading : AppColors.formSecondary,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: isMet ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
