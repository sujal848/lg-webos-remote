import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/sheets/keyboard_sheet.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/remote_top_bar.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

/// Full-bleed Magic Remote trackpad supporting single-finger cursor move,
/// tap to click, two-finger scroll, dedicated right-edge scroll rail, and a
/// quick navigation dock underneath.
class TouchpadScreen extends StatefulWidget {
  const TouchpadScreen({super.key});

  @override
  State<TouchpadScreen> createState() => _TouchpadScreenState();
}

class _TouchpadScreenState extends State<TouchpadScreen>
    with SingleTickerProviderStateMixin {
  static const double _tapDistanceThreshold = 10.0;
  static const Duration _tapMaxDuration = Duration(milliseconds: 350);

  final Map<int, Offset> _activePointers = <int, Offset>{};
  int _maxPointersInGesture = 0;
  double _totalMoveDistance = 0.0;
  DateTime? _gestureDownTime;
  Offset? _lastTouchLocal;
  bool _isTwoFingerScrolling = false;
  bool _isRailScrolling = false;
  double _railThumbFraction = 0.5;
  double? _lastRailY;
  String _gestureLabel = 'Drag to move · Tap to click';

  late final AnimationController _rippleController;

  @override
  void initState() {
    super.initState();
    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _rippleController.dispose();
    super.dispose();
  }

  Offset _centroid(Iterable<Offset> points) {
    double x = 0;
    double y = 0;
    int count = 0;
    for (final Offset p in points) {
      x += p.dx;
      y += p.dy;
      count++;
    }
    if (count == 0) {
      return Offset.zero;
    }
    return Offset(x / count, y / count);
  }

  void _onPadPointerDown(PointerDownEvent event) {
    if (_activePointers.isEmpty) {
      _maxPointersInGesture = 0;
      _totalMoveDistance = 0;
      _gestureDownTime = DateTime.now();
    }
    _activePointers[event.pointer] = event.position;
    if (_activePointers.length > _maxPointersInGesture) {
      _maxPointersInGesture = _activePointers.length;
    }
    setState(() {
      _lastTouchLocal = event.localPosition;
      _isTwoFingerScrolling = _activePointers.length >= 2;
      _gestureLabel = _isTwoFingerScrolling
          ? 'Two-finger scroll'
          : 'Pointer active';
    });
  }

  void _onPadPointerMove(
    PointerMoveEvent event,
    RemoteController controller,
  ) {
    final Offset? prev = _activePointers[event.pointer];
    if (prev == null) {
      return;
    }

    final Offset previousCentroid = _centroid(_activePointers.values);
    _activePointers[event.pointer] = event.position;
    final Offset delta = event.position - prev;
    _totalMoveDistance += delta.distance;

    if (_activePointers.length >= 2) {
      final Offset nextCentroid = _centroid(_activePointers.values);
      final Offset scrollDelta = nextCentroid - previousCentroid;
      controller.scrollPointer(scrollDelta.dx * 0.9, scrollDelta.dy * 0.9);
      setState(() {
        _lastTouchLocal = event.localPosition;
        _isTwoFingerScrolling = true;
        _gestureLabel = 'Scrolling';
      });
    } else {
      final double sensitivity = controller.settings.pointerSensitivity;
      controller.movePointer(
        delta.dx * sensitivity,
        delta.dy * sensitivity,
      );
      setState(() {
        _lastTouchLocal = event.localPosition;
        _isTwoFingerScrolling = false;
        _gestureLabel = 'Moving cursor';
      });
    }
  }

  void _onPadPointerUp(PointerUpEvent event, RemoteController controller) {
    _activePointers.remove(event.pointer);
    if (_activePointers.isNotEmpty) {
      setState(() {
        _isTwoFingerScrolling = _activePointers.length >= 2;
      });
      return;
    }

    final DateTime? downTime = _gestureDownTime;
    final Duration elapsed = downTime == null
        ? const Duration(seconds: 1)
        : DateTime.now().difference(downTime);

    final bool isTap = _maxPointersInGesture == 1 &&
        _totalMoveDistance < _tapDistanceThreshold &&
        elapsed <= _tapMaxDuration;

    if (isTap) {
      controller.clickPointer();
      _rippleController.forward(from: 0);
    }

    setState(() {
      _lastTouchLocal = isTap ? event.localPosition : null;
      _isTwoFingerScrolling = false;
      _maxPointersInGesture = 0;
      _totalMoveDistance = 0;
      _gestureDownTime = null;
      _gestureLabel = isTap ? 'Clicked' : 'Drag to move · Tap to click';
    });
  }

  void _onPadPointerCancel(PointerCancelEvent event) {
    _activePointers.remove(event.pointer);
    if (_activePointers.isEmpty) {
      setState(() {
        _lastTouchLocal = null;
        _isTwoFingerScrolling = false;
        _maxPointersInGesture = 0;
        _totalMoveDistance = 0;
        _gestureDownTime = null;
        _gestureLabel = 'Drag to move · Tap to click';
      });
    }
  }

  void _onRailDown(PointerDownEvent event, double railHeight) {
    _lastRailY = event.localPosition.dy;
    setState(() {
      _isRailScrolling = true;
      _railThumbFraction =
          railHeight > 0 ? (event.localPosition.dy / railHeight).clamp(0.1, 0.9) : 0.5;
      _gestureLabel = 'Scroll rail';
    });
  }

  void _onRailMove(
    PointerMoveEvent event,
    double railHeight,
    RemoteController controller,
  ) {
    final double prevY = _lastRailY ?? event.localPosition.dy;
    final double dy = event.localPosition.dy - prevY;
    _lastRailY = event.localPosition.dy;
    controller.scrollPointer(0, dy * 1.15);
    setState(() {
      _railThumbFraction =
          railHeight > 0 ? (event.localPosition.dy / railHeight).clamp(0.1, 0.9) : 0.5;
    });
  }

  void _onRailEnd() {
    _lastRailY = null;
    setState(() {
      _isRailScrolling = false;
      _railThumbFraction = 0.5;
      _gestureLabel = 'Drag to move · Tap to click';
    });
  }

  @override
  Widget build(BuildContext context) {
    final RemoteController controller = context.watch<RemoteController>();
    final TvState state = controller.tvState;
    final Color accent = Theme.of(context).colorScheme.primary;
    final double sensitivity = controller.settings.pointerSensitivity;
    final bool isDisconnected =
        state.status == ConnectionStatus.disconnected ||
            state.status == ConnectionStatus.sleeping ||
            state.status == ConnectionStatus.error;

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const RemoteTopBar(),

          // Compact gesture hint & sensitivity bar.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _gestureLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: _activePointers.isNotEmpty || _isRailScrolling
                              ? accent
                              : AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  key: const Key('touchpad_sensitivity_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    '${sensitivity.toStringAsFixed(1)}×',
                    style: AppColors.tabular(
                      TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Full-bleed trackpad + dedicated right-edge scroll rail.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      label:
                          'Magic Remote trackpad. Drag with one finger to move cursor, tap to click, drag with two fingers to scroll.',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(26),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            Listener(
                              key: const Key('touchpad_surface'),
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: _onPadPointerDown,
                              onPointerMove: (PointerMoveEvent e) =>
                                  _onPadPointerMove(e, controller),
                              onPointerUp: (PointerUpEvent e) =>
                                  _onPadPointerUp(e, controller),
                              onPointerCancel: _onPadPointerCancel,
                              child: AnimatedBuilder(
                                animation: _rippleController,
                                builder: (BuildContext context, _) {
                                  return DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: AppColors.deckGradient,
                                      borderRadius: BorderRadius.circular(26),
                                      border: Border.all(
                                        color: _activePointers.isNotEmpty
                                            ? accent.withOpacity(0.55)
                                            : AppColors.border,
                                        width: _activePointers.isNotEmpty
                                            ? 1.4
                                            : 1.0,
                                      ),
                                    ),
                                    child: CustomPaint(
                                      painter: _TrackpadPainter(
                                        accent: accent,
                                        touchPosition: _lastTouchLocal,
                                        isActive: _activePointers.isNotEmpty,
                                        isScrolling: _isTwoFingerScrolling,
                                        rippleProgress: _rippleController.value,
                                      ),
                                      child: const SizedBox.expand(),
                                    ),
                                  );
                                },
                              ),
                            ),

                            // Subtle center watermark when idle.
                            if (_activePointers.isEmpty && !isDisconnected)
                              IgnorePointer(
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.touch_app_outlined,
                                        size: 32,
                                        color: accent.withOpacity(0.26),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'MAGIC TRACKPAD',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 2.0,
                                          color: AppColors.textMuted
                                              .withOpacity(0.65),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '2 fingers or right rail to scroll',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textMuted
                                              .withOpacity(0.55),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                            // Non-blocking reconnect chip when offline/sleeping.
                            if (isDisconnected)
                              Positioned(
                                top: 14,
                                left: 14,
                                right: 14,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface.withOpacity(0.92),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.warning.withOpacity(0.45),
                                    ),
                                  ),
                                  child: Row(
                                    children: <Widget>[
                                      const Icon(
                                        Icons.tv_off_rounded,
                                        size: 16,
                                        color: AppColors.warning,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          state.status ==
                                                  ConnectionStatus.sleeping
                                              ? 'TV is sleeping'
                                              : 'TV offline — wake or reconnect',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          if (state.status ==
                                              ConnectionStatus.sleeping) {
                                            controller.wakeTv();
                                          } else {
                                            controller.reconnect();
                                          }
                                        },
                                        style: TextButton.styleFrom(
                                          minimumSize: const Size(48, 36),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                        ),
                                        child: Text(
                                          state.status ==
                                                  ConnectionStatus.sleeping
                                              ? 'Wake'
                                              : 'Retry',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Dedicated right-edge vertical scroll rail.
                  SizedBox(
                    width: 48,
                    child: LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints box) {
                        final double height = box.maxHeight;
                        return Semantics(
                          label: 'Vertical scroll rail',
                          child: Listener(
                            key: const Key('touchpad_scroll_rail'),
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (PointerDownEvent e) =>
                                _onRailDown(e, height),
                            onPointerMove: (PointerMoveEvent e) =>
                                _onRailMove(e, height, controller),
                            onPointerUp: (_) => _onRailEnd(),
                            onPointerCancel: (_) => _onRailEnd(),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: _isRailScrolling
                                      ? accent.withOpacity(0.65)
                                      : AppColors.border,
                                  width: _isRailScrolling ? 1.3 : 1.0,
                                ),
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: <Widget>[
                                  const Positioned(
                                    top: 12,
                                    child: Icon(
                                      Icons.keyboard_arrow_up_rounded,
                                      size: 20,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  // Brushed track centerline.
                                  Container(
                                    width: 2,
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 42,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.border,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                  // Floating glowing thumb.
                                  Align(
                                    alignment: Alignment(
                                      0,
                                      (_railThumbFraction * 2) - 1,
                                    ),
                                    child: AnimatedContainer(
                                      duration: Duration(
                                        milliseconds: _isRailScrolling ? 0 : 180,
                                      ),
                                      width: 26,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: _isRailScrolling
                                            ? accent.withOpacity(0.28)
                                            : AppColors.elevated,
                                        borderRadius: BorderRadius.circular(13),
                                        border: Border.all(
                                          color: _isRailScrolling
                                              ? accent
                                              : AppColors.border,
                                        ),
                                        boxShadow: _isRailScrolling
                                            ? <BoxShadow>[
                                                BoxShadow(
                                                  color:
                                                      accent.withOpacity(0.42),
                                                  blurRadius: 12,
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: Icon(
                                        Icons.drag_handle_rounded,
                                        size: 16,
                                        color: _isRailScrolling
                                            ? accent
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  const Positioned(
                                    bottom: 12,
                                    child: Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 20,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Quick dock: Back / Home / OK / Keyboard / Click.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _DockButton(
                    key: const Key('dock_back'),
                    semanticLabel: 'Back',
                    icon: Icons.arrow_back_rounded,
                    label: 'BACK',
                    onPressed: () => controller.pressButton(TvButton.back),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _DockButton(
                    key: const Key('dock_home'),
                    semanticLabel: 'Home',
                    icon: Icons.home_rounded,
                    label: 'HOME',
                    onPressed: () => controller.pressButton(TvButton.home),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _DockButton(
                    key: const Key('dock_ok'),
                    semanticLabel: 'OK',
                    icon: Icons.check_circle_outline_rounded,
                    label: 'OK',
                    accentColor: accent,
                    isActive: true,
                    onPressed: () => controller.pressButton(TvButton.enter),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _DockButton(
                    key: const Key('dock_keyboard'),
                    semanticLabel: 'Keyboard',
                    icon: Icons.keyboard_alt_outlined,
                    label: 'KEYS',
                    onPressed: () => showKeyboardSheet(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _DockButton(
                    key: const Key('dock_click'),
                    semanticLabel: 'Click cursor',
                    icon: Icons.ads_click_rounded,
                    label: 'CLICK',
                    onPressed: () {
                      controller.clickPointer();
                      _rippleController.forward(from: 0);
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    super.key,
    required this.semanticLabel,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.accentColor,
    this.isActive = false,
  });

  final String semanticLabel;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? accentColor;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final Color fg = accentColor ?? AppColors.textPrimary;
    return TactileButton(
      semanticLabel: semanticLabel,
      height: 54,
      borderRadius: BorderRadius.circular(16),
      activeColor: accentColor,
      isActive: isActive,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 19, color: fg),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: isActive ? fg : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackpadPainter extends CustomPainter {
  const _TrackpadPainter({
    required this.accent,
    required this.touchPosition,
    required this.isActive,
    required this.isScrolling,
    required this.rippleProgress,
  });

  final Color accent;
  final Offset? touchPosition;
  final bool isActive;
  final bool isScrolling;
  final double rippleProgress;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle precision dot grid.
    const double spacing = 26.0;
    final Paint dotPaint = Paint()
      ..color = const Color(0xFF314056).withOpacity(0.45);
    for (double x = spacing; x < size.width; x += spacing) {
      for (double y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    // Precision corner reticle brackets.
    final Paint bracketPaint = Paint()
      ..color = (isActive ? accent : AppColors.border).withOpacity(0.55)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const double pad = 16.0;
    const double len = 14.0;
    // Top-left.
    canvas.drawLine(const Offset(pad, pad), const Offset(pad + len, pad), bracketPaint);
    canvas.drawLine(const Offset(pad, pad), const Offset(pad, pad + len), bracketPaint);
    // Top-right.
    canvas.drawLine(Offset(size.width - pad, pad), Offset(size.width - pad - len, pad), bracketPaint);
    canvas.drawLine(Offset(size.width - pad, pad), Offset(size.width - pad, pad + len), bracketPaint);
    // Bottom-left.
    canvas.drawLine(Offset(pad, size.height - pad), Offset(pad + len, size.height - pad), bracketPaint);
    canvas.drawLine(Offset(pad, size.height - pad), Offset(pad, size.height - pad - len), bracketPaint);
    // Bottom-right.
    canvas.drawLine(Offset(size.width - pad, size.height - pad), Offset(size.width - pad - len, size.height - pad), bracketPaint);
    canvas.drawLine(Offset(size.width - pad, size.height - pad), Offset(size.width - pad, size.height - pad - len), bracketPaint);

    final Offset? pos = touchPosition;
    if (pos == null) {
      return;
    }

    // Active ambient cursor halo while touching.
    if (isActive) {
      final Paint glowPaint = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            accent.withOpacity(isScrolling ? 0.34 : 0.28),
            accent.withOpacity(0.0),
          ],
        ).createShader(Rect.fromCircle(center: pos, radius: 58));
      canvas.drawCircle(pos, 58, glowPaint);

      final Paint corePaint = Paint()
        ..color = accent.withOpacity(0.9);
      canvas.drawCircle(pos, isScrolling ? 8 : 5.5, corePaint);

      if (isScrolling) {
        final Paint scrollRing = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = accent.withOpacity(0.55);
        canvas.drawCircle(pos, 22, scrollRing);
      }
    }

    // Click pulse ripple.
    if (rippleProgress > 0 && rippleProgress < 1) {
      final double radius = 12 + (rippleProgress * 56);
      final double alpha = (1.0 - rippleProgress) * 0.7;
      final Paint ripplePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * (1.0 - rippleProgress * 0.5)
        ..color = accent.withOpacity(alpha);
      canvas.drawCircle(pos, radius, ripplePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrackpadPainter oldDelegate) {
    return oldDelegate.touchPosition != touchPosition ||
        oldDelegate.isActive != isActive ||
        oldDelegate.isScrolling != isScrolling ||
        oldDelegate.rippleProgress != rippleProgress ||
        oldDelegate.accent != accent;
  }
}
