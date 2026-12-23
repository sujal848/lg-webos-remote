import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/sheets/macro_editor_sheet.dart';
import 'package:pulse_remote/ui/sheets/toast_sheet.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

String _formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds.clamp(0, 86400);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  if (hours > 0) {
    return '${two(hours)}:${two(minutes)}:${two(seconds)}';
  }
  return '${two(minutes)}:${two(seconds)}';
}

/// Macros, sleep timer, TV message toast, screen-off audio-only, and color keys.
class ExtrasScreen extends StatefulWidget {
  const ExtrasScreen({super.key});

  @override
  State<ExtrasScreen> createState() => _ExtrasScreenState();
}

class _ExtrasScreenState extends State<ExtrasScreen> {
  static const List<int> _presetMinutes = <int>[15, 30, 60, 90];
  int _customMinutes = 45;

  Future<void> _confirmDeleteMacro(
    BuildContext context,
    RemoteController controller,
    RemoteMacro macro,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Macro?'),
        content: Text(
          'Remove "${macro.name}" from your quick macros?',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: AppColors.textPrimary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteMacro(macro.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RemoteController>();
    final accent = accentColorFor(controller.settings.accentPreset);
    final sleepRemaining = controller.sleepRemaining;
    final macros = controller.macros;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Macros & Timer',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'One-tap routines and TV utilities',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                TactileButton(
                  key: const Key('extras_add_macro_button'),
                  semanticLabel: 'Create new macro',
                  activeColor: accent,
                  isActive: true,
                  width: 48,
                  height: 48,
                  borderRadius: BorderRadius.circular(14),
                  onPressed: () => showMacroEditorSheet(context),
                  child: Icon(Icons.add_rounded, color: accent, size: 24),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionLabel(title: 'QUICK MACROS'),
            const SizedBox(height: 10),
            if (macros.isEmpty)
              _CardContainer(
                child: Column(
                  children: [
                    const Icon(
                      Icons.bolt_rounded,
                      color: AppColors.textMuted,
                      size: 36,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'No macros yet',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Combine app launches, volume, and input switches into one tap.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: () => showMacroEditorSheet(context),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Create Macro'),
                    ),
                  ],
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 136,
                ),
                itemCount: macros.length,
                itemBuilder: (context, index) {
                  final macro = macros[index];
                  return _MacroCard(
                    macro: macro,
                    accent: accent,
                    onRun: () => controller.runMacro(macro),
                    onEdit: () => showMacroEditorSheet(
                      context,
                      existing: macro,
                    ),
                    onDelete: () =>
                        _confirmDeleteMacro(context, controller, macro),
                  );
                },
              ),
            const SizedBox(height: 22),
            const _SectionLabel(title: 'SLEEP TIMER'),
            const SizedBox(height: 10),
            _CardContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: sleepRemaining != null
                              ? accent.withOpacity(0.18)
                              : AppColors.elevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color:
                                sleepRemaining != null ? accent : AppColors.border,
                          ),
                        ),
                        child: Icon(
                          Icons.bedtime_rounded,
                          color: sleepRemaining != null
                              ? accent
                              : AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sleepRemaining != null
                                  ? 'TV powers off in'
                                  : 'Auto-off timer',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              sleepRemaining != null
                                  ? _formatDuration(sleepRemaining)
                                  : 'Off',
                              key: const Key('sleep_timer_readout'),
                              style: AppColors.tabular(
                                TextStyle(
                                  color: sleepRemaining != null
                                      ? accent
                                      : AppColors.textPrimary,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (sleepRemaining != null)
                        Semantics(
                          button: true,
                          label: 'Cancel sleep timer',
                          child: OutlinedButton(
                            key: const Key('sleep_timer_cancel_button'),
                            onPressed: () => controller.setSleepTimer(null),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.danger,
                              side: BorderSide(
                                color: AppColors.danger.withOpacity(0.55),
                              ),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: _presetMinutes.map((minutes) {
                      final isLast = minutes == _presetMinutes.last;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: isLast ? 0 : 8),
                          child: Semantics(
                            button: true,
                            label: 'Set sleep timer to $minutes minutes',
                            child: InkWell(
                              key: Key('sleep_preset_$minutes'),
                              onTap: () => controller
                                  .setSleepTimer(Duration(minutes: minutes)),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                height: 48,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.elevated,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  '${minutes}m',
                                  style: AppColors.tabular(
                                    const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      TactileButton(
                        semanticLabel: 'Decrease custom sleep minutes',
                        width: 48,
                        height: 48,
                        borderRadius: BorderRadius.circular(12),
                        onPressed: () => setState(() {
                          _customMinutes = (_customMinutes - 5).clamp(5, 240);
                        }),
                        child: const Icon(Icons.remove_rounded, size: 20),
                      ),
                      Expanded(
                        child: Text(
                          '$_customMinutes min',
                          textAlign: TextAlign.center,
                          style: AppColors.tabular(
                            const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      TactileButton(
                        semanticLabel: 'Increase custom sleep minutes',
                        width: 48,
                        height: 48,
                        borderRadius: BorderRadius.circular(12),
                        onPressed: () => setState(() {
                          _customMinutes = (_customMinutes + 5).clamp(5, 240);
                        }),
                        child: const Icon(Icons.add_rounded, size: 20),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          key: const Key('sleep_custom_start_button'),
                          onPressed: () => controller.setSleepTimer(
                            Duration(minutes: _customMinutes),
                          ),
                          child: const Text('Start'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const _SectionLabel(title: 'QUICK TV MESSAGE'),
            const SizedBox(height: 10),
            Semantics(
              button: true,
              label: 'Open TV message toast sender',
              child: InkWell(
                key: const Key('extras_toast_card'),
                onTap: () => showToastSheet(context),
                borderRadius: BorderRadius.circular(18),
                child: _CardContainer(
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: accent.withOpacity(0.5)),
                        ),
                        child: Icon(
                          Icons.chat_bubble_outline_rounded,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Send Toast to Screen',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Pop up "Dinner is ready!" or a custom note on the TV',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const _SectionLabel(title: 'SCREEN-OFF & COLOR KEYS'),
            const SizedBox(height: 10),
            _CardContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: controller.tvState.screenOff
                              ? accent.withOpacity(0.2)
                              : AppColors.elevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: controller.tvState.screenOff
                                ? accent
                                : AppColors.border,
                          ),
                        ),
                        child: Icon(
                          controller.tvState.screenOff
                              ? Icons.visibility_off_rounded
                              : Icons.headphones_rounded,
                          color: controller.tvState.screenOff
                              ? accent
                              : AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Screen-Off Audio Only',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              controller.tvState.screenOff
                                  ? 'Display panel is off · audio stays active'
                                  : 'Listen to music or YouTube with panel off',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        key: const Key('extras_screen_off_switch'),
                        value: controller.tvState.screenOff,
                        onChanged: (_) => controller.toggleScreenOff(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _buildColorKey(
                        controller: controller,
                        button: TvButton.red,
                        label: 'Red',
                        color: AppColors.lgRed,
                      ),
                      const SizedBox(width: 10),
                      _buildColorKey(
                        controller: controller,
                        button: TvButton.green,
                        label: 'Green',
                        color: AppColors.lgGreen,
                      ),
                      const SizedBox(width: 10),
                      _buildColorKey(
                        controller: controller,
                        button: TvButton.yellow,
                        label: 'Yellow',
                        color: AppColors.lgYellow,
                      ),
                      const SizedBox(width: 10),
                      _buildColorKey(
                        controller: controller,
                        button: TvButton.blue,
                        label: 'Blue',
                        color: AppColors.lgBlue,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildColorKey({
    required RemoteController controller,
    required TvButton button,
    required String label,
    required Color color,
  }) {
    return Expanded(
      child: TactileButton(
        semanticLabel: '$label color button',
        height: 48,
        activeColor: color,
        borderColor: color.withOpacity(0.45),
        borderRadius: BorderRadius.circular(12),
        onPressed: () => controller.pressButton(button),
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.55),
                blurRadius: 10,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MacroCard extends StatelessWidget {
  const _MacroCard({
    required this.macro,
    required this.accent,
    required this.onRun,
    required this.onEdit,
    required this.onDelete,
  });

  final RemoteMacro macro;
  final Color accent;
  final VoidCallback onRun;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final stepCount = macro.steps.length;
    return Semantics(
      button: true,
      label: 'Run macro ${macro.name}',
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: Key('macro_card_${macro.id}'),
          onTap: onRun,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
              gradient: AppColors.keyGradient,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: accent.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: accent.withOpacity(0.4)),
                      ),
                      child: Icon(
                        macroIconFor(macro.iconName),
                        color: accent,
                        size: 20,
                      ),
                    ),
                    const Spacer(),
                    PopupMenuButton<String>(
                      color: AppColors.elevated,
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                      onSelected: (choice) {
                        if (choice == 'edit') {
                          onEdit();
                        } else if (choice == 'delete') {
                          onDelete();
                        }
                      },
                      itemBuilder: (_) => const <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(Icons.edit_outlined, size: 18),
                              SizedBox(width: 8),
                              Text('Edit'),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: AppColors.danger,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Delete',
                                style: TextStyle(color: AppColors.danger),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    macro.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$stepCount ${stepCount == 1 ? 'step' : 'steps'}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardContainer extends StatelessWidget {
  const _CardContainer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}
