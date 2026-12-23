import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

/// Sculpted circular hardware D-pad with hold-to-repeat directional buttons
/// and a recessed glowing OK button at center.
class DpadWidget extends StatelessWidget {
  const DpadWidget({
    super.key,
    required this.onDirection,
    required this.onOk,
    this.onOkLongPress,
    this.enabled = true,
    this.size = 228,
  });

  final ValueChanged<TvButton> onDirection;
  final VoidCallback onOk;
  final VoidCallback? onOkLongPress;
  final bool enabled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Color accent = Theme.of(context).colorScheme.primary;
    final double clampedSize = size.clamp(196.0, 256.0);
    final double okSize = clampedSize * 0.36;
    final double armSize = clampedSize * 0.27;
    final double inset = clampedSize * 0.055;

    return Semantics(
      container: true,
      label: 'Navigation D-pad',
      child: SizedBox(
        width: clampedSize,
        height: clampedSize,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // Outer machined circular dial housing.
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  center: Alignment(0, -0.35),
                  radius: 0.95,
                  colors: <Color>[
                    Color(0xFF1F2A3B),
                    Color(0xFF111722),
                    Color(0xFF0A0E14),
                  ],
                  stops: <double>[0.0, 0.58, 1.0],
                ),
                border: Border.all(
                  color: const Color(0xFF2B384D),
                  width: 1.4,
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0xA6000000),
                    offset: Offset(0, 14),
                    blurRadius: 30,
                  ),
                  BoxShadow(
                    color: Color(0x0DFFFFFF),
                    offset: Offset(0, -1),
                    blurRadius: 1,
                  ),
                ],
              ),
              child: CustomPaint(
                size: Size.square(clampedSize),
                painter: _DpadDialPainter(accent: accent),
              ),
            ),

            // Up button.
            Positioned(
              top: inset,
              child: TactileButton(
                key: const Key('dpad_up'),
                semanticLabel: 'Up',
                enabled: enabled,
                width: armSize,
                height: armSize,
                minWidth: 48,
                minHeight: 48,
                shape: BoxShape.circle,
                backgroundColor: Colors.transparent,
                borderColor: Colors.transparent,
                gradient: const LinearGradient(colors: <Color>[
                  Colors.transparent,
                  Colors.transparent,
                ]),
                padding: EdgeInsets.zero,
                onRepeat: () => onDirection(TvButton.up),
                child: const Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: 32,
                  color: AppColors.textPrimary,
                ),
              ),
            ),

            // Down button.
            Positioned(
              bottom: inset,
              child: TactileButton(
                key: const Key('dpad_down'),
                semanticLabel: 'Down',
                enabled: enabled,
                width: armSize,
                height: armSize,
                minWidth: 48,
                minHeight: 48,
                shape: BoxShape.circle,
                backgroundColor: Colors.transparent,
                borderColor: Colors.transparent,
                gradient: const LinearGradient(colors: <Color>[
                  Colors.transparent,
                  Colors.transparent,
                ]),
                padding: EdgeInsets.zero,
                onRepeat: () => onDirection(TvButton.down),
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 32,
                  color: AppColors.textPrimary,
                ),
              ),
            ),

            // Left button.
            Positioned(
              left: inset,
              child: TactileButton(
                key: const Key('dpad_left'),
                semanticLabel: 'Left',
                enabled: enabled,
                width: armSize,
                height: armSize,
                minWidth: 48,
                minHeight: 48,
                shape: BoxShape.circle,
                backgroundColor: Colors.transparent,
                borderColor: Colors.transparent,
                gradient: const LinearGradient(colors: <Color>[
                  Colors.transparent,
                  Colors.transparent,
                ]),
                padding: EdgeInsets.zero,
                onRepeat: () => onDirection(TvButton.left),
                child: const Icon(
                  Icons.keyboard_arrow_left_rounded,
                  size: 32,
                  color: AppColors.textPrimary,
                ),
              ),
            ),

            // Right button.
            Positioned(
              right: inset,
              child: TactileButton(
                key: const Key('dpad_right'),
                semanticLabel: 'Right',
                enabled: enabled,
                width: armSize,
                height: armSize,
                minWidth: 48,
                minHeight: 48,
                shape: BoxShape.circle,
                backgroundColor: Colors.transparent,
                borderColor: Colors.transparent,
                gradient: const LinearGradient(colors: <Color>[
                  Colors.transparent,
                  Colors.transparent,
                ]),
                padding: EdgeInsets.zero,
                onRepeat: () => onDirection(TvButton.right),
                child: const Icon(
                  Icons.keyboard_arrow_right_rounded,
                  size: 32,
                  color: AppColors.textPrimary,
                ),
              ),
            ),

            // Recessed glowing center OK button.
            TactileButton(
              key: const Key('dpad_ok'),
              semanticLabel: 'OK',
              enabled: enabled,
              width: okSize,
              height: okSize,
              minWidth: 64,
              minHeight: 64,
              shape: BoxShape.circle,
              activeColor: accent,
              borderColor: accent.withOpacity(0.55),
              showGlow: enabled,
              gradient: const RadialGradient(
                center: Alignment(0, -0.35),
                radius: 0.9,
                colors: <Color>[
                  Color(0xFF1F2B3E),
                  Color(0xFF0E141E),
                ],
              ),
              padding: EdgeInsets.zero,
              onPressed: onOk,
              onLongPress: onOkLongPress,
              child: Text(
                'OK',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.4,
                  color: enabled ? AppColors.textPrimary : AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DpadDialPainter extends CustomPainter {
  const _DpadDialPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = size.width / 2;

    // Inner recessed ring groove.
    final Paint groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = const Color(0xFF222D3E);
    canvas.drawCircle(center, radius * 0.44, groovePaint);

    // Subtle specular top arc.
    final Paint sheenPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0x38FFFFFF),
          Color(0x00FFFFFF),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius - 2));
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 2),
      math.pi * 1.12,
      math.pi * 0.76,
      false,
      sheenPaint,
    );

    // Diagonal etched hairline dividers separating the 4 directional zones.
    final Paint dividerPaint = Paint()
      ..color = const Color(0x1EFFFFFF)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    const List<double> angles = <double>[
      math.pi * 0.25,
      math.pi * 0.75,
      math.pi * 1.25,
      math.pi * 1.75,
    ];
    for (final double angle in angles) {
      final Offset start = Offset(
        center.dx + math.cos(angle) * radius * 0.50,
        center.dy + math.sin(angle) * radius * 0.50,
      );
      final Offset end = Offset(
        center.dx + math.cos(angle) * radius * 0.87,
        center.dy + math.sin(angle) * radius * 0.87,
      );
      canvas.drawLine(start, end, dividerPaint);
    }

    // Whisper-soft outer accent rim halo.
    final Paint accentHalo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = accent.withOpacity(0.14);
    canvas.drawCircle(center, radius * 0.94, accentHalo);
  }

  @override
  bool shouldRepaint(covariant _DpadDialPainter oldDelegate) {
    return oldDelegate.accent != accent;
  }
}
