import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

/// Tactile hardware-style button with press scale animation, active glow,
/// accessibility semantics, and optional hold-to-repeat timer support.
class TactileButton extends StatefulWidget {
  const TactileButton({
    super.key,
    required this.child,
    required this.semanticLabel,
    this.onPressed,
    this.onRepeat,
    this.onLongPress,
    this.backgroundColor,
    this.activeColor,
    this.borderColor,
    this.gradient,
    this.isActive = false,
    this.showGlow = false,
    this.elevated = true,
    this.enabled = true,
    this.width,
    this.height,
    this.minWidth = 48,
    this.minHeight = 48,
    this.padding = const EdgeInsets.all(8),
    this.borderRadius,
    this.shape = BoxShape.rectangle,
    this.repeatDelay = const Duration(milliseconds: 380),
    this.repeatInterval = const Duration(milliseconds: 105),
    this.tooltip,
  });

  final Widget child;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final VoidCallback? onRepeat;
  final VoidCallback? onLongPress;
  final Color? backgroundColor;
  final Color? activeColor;
  final Color? borderColor;
  final Gradient? gradient;
  final bool isActive;
  final bool showGlow;
  final bool elevated;
  final bool enabled;
  final double? width;
  final double? height;
  final double minWidth;
  final double minHeight;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;
  final BoxShape shape;
  final Duration repeatDelay;
  final Duration repeatInterval;
  final String? tooltip;

  @override
  State<TactileButton> createState() => _TactileButtonState();
}

class _TactileButtonState extends State<TactileButton> {
  static const double _pressedScale = 0.93;
  static const Duration _pressDownDuration = Duration(milliseconds: 80);
  static const Duration _releaseDuration = Duration(milliseconds: 140);

  bool _isPressed = false;
  bool _repeatTriggeredThisPress = false;
  Timer? _repeatDelayTimer;
  Timer? _repeatTimer;

  bool get _isInteractive =>
      widget.enabled &&
      (widget.onPressed != null ||
          widget.onRepeat != null ||
          widget.onLongPress != null);

  @override
  void didUpdateWidget(covariant TactileButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || widget.onRepeat == null) {
      _cancelRepeatTimers();
    }
  }

  @override
  void deactivate() {
    _cancelRepeatTimers();
    super.deactivate();
  }

  @override
  void dispose() {
    _cancelRepeatTimers();
    super.dispose();
  }

  void _cancelRepeatTimers() {
    _repeatDelayTimer?.cancel();
    _repeatDelayTimer = null;
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  void _handleTapDown(TapDownDetails details) {
    if (!_isInteractive) {
      return;
    }
    setState(() => _isPressed = true);
    _repeatTriggeredThisPress = false;
    _cancelRepeatTimers();

    if (widget.onRepeat != null) {
      _repeatTriggeredThisPress = true;
      widget.onRepeat!.call();
      _repeatDelayTimer = Timer(widget.repeatDelay, () {
        if (!mounted || !_isPressed || !widget.enabled) {
          return;
        }
        _repeatTimer = Timer.periodic(widget.repeatInterval, (_) {
          if (!mounted || !_isPressed || !widget.enabled) {
            _cancelRepeatTimers();
            return;
          }
          widget.onRepeat?.call();
        });
      });
    }
  }

  void _handleTapUp(TapUpDetails details) {
    _cancelRepeatTimers();
    if (_isPressed && mounted) {
      setState(() => _isPressed = false);
    }
  }

  void _handleTapCancel() {
    _cancelRepeatTimers();
    _repeatTriggeredThisPress = false;
    if (_isPressed && mounted) {
      setState(() => _isPressed = false);
    }
  }

  void _handleTap() {
    if (!_isInteractive) {
      return;
    }
    // Avoid double-firing when onRepeat already fired on tap down.
    if (_repeatTriggeredThisPress) {
      _repeatTriggeredThisPress = false;
      return;
    }
    if (widget.onPressed != null) {
      widget.onPressed!.call();
    } else if (widget.onRepeat != null) {
      widget.onRepeat!.call();
    }
  }

  void _handleSemanticTap() {
    if (!_isInteractive) {
      return;
    }
    if (widget.onPressed != null) {
      widget.onPressed!.call();
    } else if (widget.onRepeat != null) {
      widget.onRepeat!.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = widget.activeColor ?? Theme.of(context).colorScheme.primary;
    final bool isCircle = widget.shape == BoxShape.circle;
    final BorderRadius effectiveRadius =
        widget.borderRadius ?? BorderRadius.circular(16);

    final Color baseFill = widget.isActive
        ? accent.withOpacity(0.18)
        : (widget.backgroundColor ?? AppColors.elevated);

    final Color resolvedFill = _isPressed
        ? (widget.isActive ? accent.withOpacity(0.28) : AppColors.pressed)
        : baseFill;

    final Color resolvedBorder = widget.isActive
        ? accent.withOpacity(0.75)
        : (_isPressed
            ? accent.withOpacity(0.42)
            : (widget.borderColor ?? AppColors.border));

    final bool isTransparent = widget.backgroundColor == Colors.transparent;
    final bool shouldGlow =
        widget.enabled && (widget.showGlow || widget.isActive || _isPressed);

    final List<BoxShadow> shadows = <BoxShadow>[
      if (shouldGlow)
        BoxShadow(
          color: accent.withOpacity(
            widget.isActive
                ? 0.28
                : (_isPressed ? (isTransparent ? 0.16 : 0.22) : 0.16),
          ),
          blurRadius: widget.isActive ? 18 : 12,
          spreadRadius: 0,
        ),
      if (!_isPressed && widget.enabled && widget.elevated && !isTransparent)
        const BoxShadow(
          color: Color(0x66000000),
          offset: Offset(0, 4),
          blurRadius: 10,
        ),
    ];

    final Gradient? effectiveGradient =
        widget.isActive || _isPressed || widget.backgroundColor != null
            ? widget.gradient
            : (widget.gradient ?? AppColors.keyGradient);

    final Color effectiveColor =
        isTransparent && _isPressed ? accent.withOpacity(0.14) : resolvedFill;

    Widget buttonBody = AnimatedScale(
      scale: _isPressed ? _pressedScale : 1.0,
      duration: _isPressed ? _pressDownDuration : _releaseDuration,
      curve: _isPressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: AnimatedOpacity(
        opacity: widget.enabled ? 1.0 : 0.42,
        duration: const Duration(milliseconds: 150),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          width: widget.width,
          height: widget.height,
          constraints: BoxConstraints(
            minWidth: widget.minWidth,
            minHeight: widget.minHeight,
          ),
          padding: widget.padding,
          decoration: BoxDecoration(
            shape: widget.shape,
            borderRadius: isCircle ? null : effectiveRadius,
            color: (effectiveGradient == null || (isTransparent && _isPressed))
                ? effectiveColor
                : null,
            gradient: (isTransparent && _isPressed) ? null : effectiveGradient,
            border: Border.all(
              color: resolvedBorder,
              width: widget.isActive ? 1.3 : 1.0,
            ),
            boxShadow: shadows,
          ),
          child: Center(
            widthFactor: widget.width == null ? 1.0 : null,
            heightFactor: widget.height == null ? 1.0 : null,
            child: widget.child,
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      buttonBody = Tooltip(
        message: widget.tooltip!,
        child: buttonBody,
      );
    }

    return Semantics(
      button: true,
      enabled: _isInteractive,
      selected: widget.isActive ? true : null,
      label: widget.semanticLabel,
      onTap: _isInteractive ? _handleSemanticTap : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _isInteractive ? _handleTapDown : null,
          onTapUp: _isInteractive ? _handleTapUp : null,
          onTapCancel: _isInteractive ? _handleTapCancel : null,
          onTap: _isInteractive ? _handleTap : null,
          onLongPress: _isInteractive ? widget.onLongPress : null,
          child: buttonBody,
        ),
      ),
    );
  }
}
