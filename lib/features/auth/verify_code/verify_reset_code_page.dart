import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_primary_button.dart';
import '../auth_navigation.dart';
import '../auth_routes.dart';
import '../domain/auth_failure.dart';
import '../forgot_password/forgot_password_page.dart';
import '../widgets/auth_back_link.dart';
import '../widgets/auth_scaffold.dart';
import 'widgets/pin_code_field.dart';

/// Returns whether [code] is the reset code that was sent to [email].
typedef ResetCodeVerifier = Future<bool> Function(String email, String code);

/// Second password-recovery step: the code sent by email, with an expiry
/// countdown and a resend cooldown.
///
/// Backend verification and resend handlers are required; an unconnected page
/// never claims that a code is valid or that an email has been sent.
class VerifyResetCodePage extends StatefulWidget {
  const VerifyResetCodePage({
    super.key,
    required this.email,
    this.onVerifyCode,
    this.onResendCode,
    this.codeLength = 4,
    this.codeLifetime = const Duration(minutes: 10),
    this.resendCooldown = const Duration(minutes: 1),
  });

  final String email;
  final ResetCodeVerifier? onVerifyCode;
  final PasswordResetHandler? onResendCode;
  final int codeLength;
  final Duration codeLifetime;
  final Duration resendCooldown;

  @override
  State<VerifyResetCodePage> createState() => _VerifyResetCodePageState();
}

class _VerifyResetCodePageState extends State<VerifyResetCodePage> {
  final _codeController = TextEditingController();
  final _codeFocusNode = FocusNode();
  Timer? _ticker;
  int _elapsedSeconds = 0;
  Duration? _codeLifetime;
  String _lastCode = '';
  String? _error;
  bool _isVerifying = false;
  bool _isResending = false;

  int get _codeSecondsLeft =>
      _secondsLeft(_codeLifetime ?? widget.codeLifetime);
  int get _resendSecondsLeft => _secondsLeft(widget.resendCooldown);
  bool get _isExpired => _codeSecondsLeft == 0;

  int _secondsLeft(Duration limit) {
    final left = limit.inSeconds - _elapsedSeconds;
    return left < 0 ? 0 : left;
  }

  @override
  void initState() {
    super.initState();
    _codeController.addListener(_onCodeChanged);
    _startCountdown();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _codeController
      ..removeListener(_onCodeChanged)
      ..dispose();
    _codeFocusNode.dispose();
    super.dispose();
  }

  void _startCountdown({bool resent = false}) {
    _codeLifetime = resent ? const Duration(minutes: 10) : widget.codeLifetime;
    _ticker?.cancel();
    _elapsedSeconds = 0;
    final lastSecond = _codeLifetime! > widget.resendCooldown
        ? _codeLifetime!.inSeconds
        : widget.resendCooldown.inSeconds;
    _ticker = Timer.periodic(const Duration(seconds: 1), (ticker) {
      setState(() => _elapsedSeconds = ticker.tick);
      if (_elapsedSeconds >= lastSecond) ticker.cancel();
    });
  }

  void _onCodeChanged() {
    final code = _codeController.text;
    if (code == _lastCode) return;
    _lastCode = code;
    if (_error != null) setState(() => _error = null);
    if (code.length == widget.codeLength) _verify();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _verify() async {
    if (_isVerifying || _isResending) return;
    final code = _codeController.text;
    if (code.length < widget.codeLength) {
      setState(
        () => _error = 'Кодын ${widget.codeLength} оронг бүрэн оруулна уу.',
      );
      return;
    }
    if (_isExpired) {
      setState(() => _error = 'Кодын хугацаа дууссан. Шинэ код авна уу.');
      return;
    }

    setState(() => _isVerifying = true);
    try {
      final onVerifyCode = widget.onVerifyCode;
      if (onVerifyCode == null) {
        throw const AuthFailure(
          'Код шалгах үйлчилгээ одоогоор холбогдоогүй байна.',
        );
      }
      final isCorrect = await onVerifyCode(widget.email, code);
      if (!mounted) return;
      if (!isCorrect) {
        _codeController.clear();
        setState(() => _error = 'Код буруу байна. Дахин оролдоно уу.');
        _codeFocusNode.requestFocus();
        return;
      }
      _ticker?.cancel();
      FocusScope.of(context).unfocus();
      context.go(AuthRoutes.resetPasswordLocation(widget.email));
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = authErrorMessage(
            error,
            'Код шалгахад алдаа гарлаа. Дахин оролдоно уу.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  Future<void> _resend() async {
    if (_isVerifying || _isResending || _resendSecondsLeft > 0) return;
    setState(() => _isResending = true);
    try {
      final action = widget.onResendCode;
      if (action == null) {
        throw const AuthFailure(
          'Код дахин илгээх үйлчилгээ одоогоор холбогдоогүй байна.',
        );
      }
      await action(widget.email);
      if (!mounted) return;
      _codeController.clear();
      setState(() {
        _error = null;
        _startCountdown(resent: true);
      });
      _showMessage('Шинэ код илгээлээ. Имэйлээ шалгана уу.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          authErrorMessage(
            error,
            'Код дахин илгээхэд алдаа гарлаа. Дахин оролдоно уу.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  static String _clock(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }

  @override
  Widget build(BuildContext context) {
    final isExpired = _isExpired;
    final resendSecondsLeft = _resendSecondsLeft;
    final destination = widget.email.isEmpty ? 'таны имэйл' : widget.email;
    return AuthScaffold(
      title: 'Код баталгаажуулах',
      titleSpacing: 8,
      children: [
        Text.rich(
          TextSpan(
            text: '${widget.codeLength} оронтой кодыг ',
            children: [
              TextSpan(
                text: destination,
                style: const TextStyle(
                  color: AppColors.gold,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const TextSpan(
                text: ' хаяг руу илгээлээ. Имэйлээ шалгаад кодоо оруулна уу.',
              ),
            ],
          ),
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 13,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 26),
        PinCodeField(
          controller: _codeController,
          focusNode: _codeFocusNode,
          length: widget.codeLength,
          hasError: _error != null,
          readOnly: _isVerifying || _isResending,
          onSubmitted: (_) => _verify(),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 10),
          Text(
            error,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.danger,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 18),
        _CountdownLabel(
          isExpired: isExpired,
          text: isExpired
              ? 'Кодын хугацаа дууслаа'
              : 'Код хүчинтэй: ${_clock(_codeSecondsLeft)}',
        ),
        const SizedBox(height: 20),
        AppPrimaryButton(
          label: 'Баталгаажуулах',
          onPressed: _verify,
          isLoading: _isVerifying,
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            const Text(
              'Код ирээгүй юу?',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            TextButton(
              onPressed:
                  resendSecondsLeft == 0 && !_isResending && !_isVerifying
                  ? _resend
                  : null,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.gold,
                disabledForegroundColor: AppColors.muted,
                minimumSize: Size.zero,
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                resendSecondsLeft == 0
                    ? 'Дахин илгээх'
                    : 'Дахин илгээх (${_clock(resendSecondsLeft)})',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        AuthBackLink(
          label: 'Имэйл хаяг солих',
          onPressed: () => AuthNavigation.back(
            context,
            fallbackLocation: AuthRoutes.forgotPassword,
          ),
        ),
      ],
    );
  }
}

class _CountdownLabel extends StatelessWidget {
  const _CountdownLabel({required this.isExpired, required this.text});

  final bool isExpired;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          isExpired ? Icons.timer_off_outlined : Icons.timer_outlined,
          size: 17,
          color: isExpired ? AppColors.danger : AppColors.gold,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              color: isExpired ? AppColors.danger : AppColors.heading,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
