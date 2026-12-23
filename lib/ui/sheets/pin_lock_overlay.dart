import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

/// Full-screen OLED PIN lock gate shown when app lock is enabled and locked.
class PinLockOverlay extends StatefulWidget {
  const PinLockOverlay({super.key});

  @override
  State<PinLockOverlay> createState() => _PinLockOverlayState();
}

class _PinLockOverlayState extends State<PinLockOverlay>
    with SingleTickerProviderStateMixin {
  static const int _pinLength = 4;
  static const int _maxAttempts = 5;
  static const int _lockoutSeconds = 30;

  late final AnimationController _shakeController;
  late final Animation<double> _shakeOffset;

  String _enteredPin = '';
  int _failedAttempts = 0;
  int _lockoutRemaining = 0;
  String? _errorMessage;
  Timer? _lockoutTimer;

  bool get _isLockedOut => _lockoutRemaining > 0;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _shakeOffset = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 0, end: -14),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: -14, end: 14),
        weight: 2,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 14, end: -10),
        weight: 2,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: -10, end: 10),
        weight: 2,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 10, end: -4),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: -4, end: 0),
        weight: 1,
      ),
    ]).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _shakeController.dispose();
    super.dispose();
  }

  void _startLockout() {
    _lockoutTimer?.cancel();
    setState(() {
      _lockoutRemaining = _lockoutSeconds;
      _errorMessage =
          'Too many wrong attempts. Try again in ${_lockoutSeconds}s.';
    });
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_lockoutRemaining <= 1) {
        timer.cancel();
        setState(() {
          _lockoutRemaining = 0;
          _failedAttempts = 0;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _lockoutRemaining -= 1;
          _errorMessage =
              'Too many wrong attempts. Try again in ${_lockoutRemaining}s.';
        });
      }
    });
  }

  void _onDigitPressed(RemoteController controller, String digit) {
    if (_isLockedOut || _enteredPin.length >= _pinLength) {
      return;
    }

    setState(() {
      _enteredPin += digit;
      _errorMessage = null;
    });

    if (_enteredPin.length == _pinLength) {
      final attempt = _enteredPin;
      final unlocked = controller.unlockWithPin(attempt);
      if (unlocked) {
        setState(() {
          _enteredPin = '';
          _failedAttempts = 0;
          _errorMessage = null;
        });
        return;
      }

      _failedAttempts += 1;
      _shakeController.forward(from: 0);
      if (_failedAttempts >= _maxAttempts) {
        setState(() => _enteredPin = '');
        _startLockout();
      } else {
        final left = _maxAttempts - _failedAttempts;
        setState(() {
          _enteredPin = '';
          _errorMessage =
              'Incorrect PIN. $left ${left == 1 ? 'attempt' : 'attempts'} left.';
        });
      }
    }
  }

  void _onBackspace() {
    if (_isLockedOut || _enteredPin.isEmpty) {
      return;
    }
    setState(() {
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      _errorMessage = null;
    });
  }

  void _onClear() {
    if (_isLockedOut || _enteredPin.isEmpty) {
      return;
    }
    setState(() {
      _enteredPin = '';
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RemoteController>();
    final accent = accentColorFor(controller.settings.accentPreset);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.surface,
                      border: Border.all(
                        color: _isLockedOut
                            ? AppColors.danger.withOpacity(0.6)
                            : accent.withOpacity(0.5),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (_isLockedOut ? AppColors.danger : accent)
                              .withOpacity(0.22),
                          blurRadius: 24,
                        ),
                      ],
                    ),
                    child: Icon(
                      _isLockedOut ? Icons.lock_clock_rounded : Icons.lock_rounded,
                      color: _isLockedOut ? AppColors.danger : accent,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'PulseRemote Locked',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Enter your 4-digit PIN to continue',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 28),
                  AnimatedBuilder(
                    animation: _shakeOffset,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(_shakeOffset.value, 0),
                      child: child,
                    ),
                    child: Semantics(
                      label:
                          '${_enteredPin.length} of $_pinLength PIN digits entered',
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List<Widget>.generate(_pinLength, (index) {
                          final filled = index < _enteredPin.length;
                          final hasError = _errorMessage != null && !filled;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: filled ? accent : AppColors.surface,
                              border: Border.all(
                                color: hasError
                                    ? AppColors.danger.withOpacity(0.75)
                                    : (filled ? accent : AppColors.border),
                                width: filled ? 2 : 1.5,
                              ),
                              boxShadow: filled
                                  ? [
                                      BoxShadow(
                                        color: accent.withOpacity(0.45),
                                        blurRadius: 12,
                                      ),
                                    ]
                                  : null,
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 36,
                    child: Center(
                      child: _errorMessage != null
                          ? Semantics(
                              liveRegion: true,
                              child: Text(
                                _errorMessage!,
                                key: const Key('pin_error_text'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildKeypadRow(controller, accent, const <String>['1', '2', '3']),
                  const SizedBox(height: 14),
                  _buildKeypadRow(controller, accent, const <String>['4', '5', '6']),
                  const SizedBox(height: 14),
                  _buildKeypadRow(controller, accent, const <String>['7', '8', '9']),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      TactileButton(
                        key: const Key('pin_clear_button'),
                        semanticLabel: 'Clear PIN',
                        enabled: !_isLockedOut && _enteredPin.isNotEmpty,
                        width: 72,
                        height: 72,
                        shape: BoxShape.circle,
                        backgroundColor: AppColors.surface,
                        activeColor: accent,
                        onPressed: _onClear,
                        child: const Text(
                          'CLR',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      _buildDigitButton(controller, accent, '0'),
                      TactileButton(
                        key: const Key('pin_backspace_button'),
                        semanticLabel: 'Delete last digit',
                        enabled: !_isLockedOut && _enteredPin.isNotEmpty,
                        width: 72,
                        height: 72,
                        shape: BoxShape.circle,
                        backgroundColor: AppColors.surface,
                        activeColor: accent,
                        onPressed: _onBackspace,
                        child: const Icon(
                          Icons.backspace_outlined,
                          color: AppColors.textPrimary,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadRow(
    RemoteController controller,
    Color accent,
    List<String> digits,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits
          .map((digit) => _buildDigitButton(controller, accent, digit))
          .toList(),
    );
  }

  Widget _buildDigitButton(
    RemoteController controller,
    Color accent,
    String digit,
  ) {
    return TactileButton(
      key: Key('pin_digit_$digit'),
      semanticLabel: 'Digit $digit',
      enabled: !_isLockedOut,
      width: 72,
      height: 72,
      shape: BoxShape.circle,
      activeColor: accent,
      onPressed: () => _onDigitPressed(controller, digit),
      child: Text(
        digit,
        style: AppColors.tabular(
          const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 24,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
