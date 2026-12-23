import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/screens/settings_devices_screen.dart';
import 'package:pulse_remote/ui/sheets/keyboard_sheet.dart';
import 'package:pulse_remote/ui/sheets/toast_sheet.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

/// Shared OLED header bar displaying active TV name, live connection dot,
/// optional DEMO badge, sleep countdown chip, and quick action buttons.
class RemoteTopBar extends StatelessWidget {
  const RemoteTopBar({
    super.key,
    this.titleOverride,
    this.trailingExtra,
  });

  final String? titleOverride;
  final Widget? trailingExtra;

  @override
  Widget build(BuildContext context) {
    final RemoteController controller = context.watch<RemoteController>();
    final TvState state = controller.tvState;
    final Color accent = Theme.of(context).colorScheme.primary;
    final String tvName = titleOverride ??
        state.tvName ??
        controller.activeDevice?.name ??
        'LG webOS TV';

    final _StatusVisual statusVisual = _statusVisualFor(state.status, accent);
    final Duration? sleepRemaining = controller.sleepRemaining;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  tvName,
                  key: const Key('topbar_tv_name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    // Live connection status pill.
                    Container(
                      key: const Key('topbar_status_pill'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusVisual.color.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: statusVisual.color.withOpacity(0.35),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: statusVisual.color,
                              boxShadow: statusVisual.glow
                                  ? <BoxShadow>[
                                      BoxShadow(
                                        color:
                                            statusVisual.color.withOpacity(0.75),
                                        blurRadius: 6,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            statusVisual.label,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                              color: statusVisual.color,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // DEMO indicator badge.
                    if (controller.isDemoMode)
                      Container(
                        key: const Key('topbar_demo_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: AppColors.warning.withOpacity(0.55),
                            width: 0.9,
                          ),
                        ),
                        child: const Text(
                          'DEMO',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: AppColors.warning,
                          ),
                        ),
                      ),

                    // Active sleep countdown chip.
                    if (sleepRemaining != null)
                      Container(
                        key: const Key('topbar_sleep_chip'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.13),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: accent.withOpacity(0.45),
                            width: 0.9,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.bedtime_rounded,
                              size: 11,
                              color: accent,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatDuration(sleepRemaining),
                              style: AppColors.tabular(
                                TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (trailingExtra != null) ...<Widget>[
            trailingExtra!,
            const SizedBox(width: 4),
          ],
          _TopIconButton(
            key: const Key('topbar_keyboard_btn'),
            icon: Icons.keyboard_alt_outlined,
            semanticLabel: 'Open TV keyboard',
            tooltip: 'Keyboard',
            onPressed: () => showKeyboardSheet(context),
          ),
          const SizedBox(width: 4),
          _TopIconButton(
            key: const Key('topbar_toast_btn'),
            icon: Icons.chat_bubble_outline_rounded,
            semanticLabel: 'Send message to TV',
            tooltip: 'TV Message',
            onPressed: () => showToastSheet(context),
          ),
          const SizedBox(width: 4),
          _TopIconButton(
            key: const Key('topbar_settings_btn'),
            icon: Icons.tune_rounded,
            semanticLabel: 'Open settings and devices',
            tooltip: 'Settings',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SettingsDevicesScreen(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  static _StatusVisual _statusVisualFor(ConnectionStatus status, Color accent) {
    return switch (status) {
      ConnectionStatus.connected => const _StatusVisual(
          label: 'Connected',
          color: AppColors.success,
          glow: true,
        ),
      ConnectionStatus.connecting => const _StatusVisual(
          label: 'Connecting…',
          color: AppColors.warning,
          glow: true,
        ),
      ConnectionStatus.discovering => _StatusVisual(
          label: 'Scanning…',
          color: accent,
          glow: true,
        ),
      ConnectionStatus.awaitingPairing => const _StatusVisual(
          label: 'Accept on TV',
          color: AppColors.warning,
          glow: true,
        ),
      ConnectionStatus.sleeping => const _StatusVisual(
          label: 'Sleeping',
          color: AppColors.textSecondary,
          glow: false,
        ),
      ConnectionStatus.error => const _StatusVisual(
          label: 'Error',
          color: AppColors.danger,
          glow: true,
        ),
      ConnectionStatus.disconnected => const _StatusVisual(
          label: 'Offline',
          color: AppColors.textSecondary,
          glow: false,
        ),
    };
  }

  static String _formatDuration(Duration d) {
    final Duration clamped = d.isNegative ? Duration.zero : d;
    final int hours = clamped.inHours;
    final int minutes = clamped.inMinutes.remainder(60);
    final int seconds = clamped.inSeconds.remainder(60);
    final String mm = minutes.toString().padLeft(2, '0');
    final String ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }
}

class _StatusVisual {
  const _StatusVisual({
    required this.label,
    required this.color,
    required this.glow,
  });

  final String label;
  final Color color;
  final bool glow;
}

class _TopIconButton extends StatelessWidget {
  const _TopIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String semanticLabel;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TactileButton(
      semanticLabel: semanticLabel,
      tooltip: tooltip,
      width: 48,
      height: 48,
      minWidth: 48,
      minHeight: 48,
      padding: EdgeInsets.zero,
      shape: BoxShape.circle,
      backgroundColor: AppColors.surface,
      borderColor: AppColors.subtleBorder,
      elevated: false,
      onPressed: onPressed,
      child: Icon(
        icon,
        size: 20,
        color: AppColors.textPrimary,
      ),
    );
  }
}
