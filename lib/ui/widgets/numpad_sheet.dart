import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

/// Opens a sleek modal drawer with digits 0-9, Dash, List, and Backspace keys.
Future<void> showNumpadSheet(BuildContext context) {
  final RemoteController controller = context.read<RemoteController>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) {
      return ChangeNotifierProvider<RemoteController>.value(
        value: controller,
        child: const NumpadSheetContent(),
      );
    },
  );
}

/// Reusable OLED numeric keypad content for channel entry and PIN/menu input.
class NumpadSheetContent extends StatelessWidget {
  const NumpadSheetContent({super.key});

  @override
  Widget build(BuildContext context) {
    final RemoteController controller = context.watch<RemoteController>();
    final TvState state = controller.tvState;
    final Color accent = Theme.of(context).colorScheme.primary;
    final String? channelNum = state.currentChannelNumber;
    final String? channelName = state.currentChannelName;

    return Container(
      key: const Key('numpad_sheet'),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(
          top: BorderSide(color: AppColors.border, width: 1),
          left: BorderSide(color: AppColors.border, width: 1),
          right: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Drag handle.
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 16),

          // Header row with channel indicator.
          Row(
            children: <Widget>[
              Text(
                'NUMBER PAD',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.textSecondary,
                      letterSpacing: 1.4,
                    ),
              ),
              const SizedBox(width: 10),
              if (channelNum != null && channelNum.isNotEmpty)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: accent.withOpacity(0.4)),
                    ),
                    child: Text(
                      channelName != null && channelName.isNotEmpty
                          ? 'CH $channelNum · $channelName'
                          : 'CH $channelNum',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppColors.tabular(
                        TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: 'Close number pad',
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Digit rows 1-9.
          _buildDigitRow(
            controller: controller,
            items: const <(String, TvButton)>[
              ('1', TvButton.num1),
              ('2', TvButton.num2),
              ('3', TvButton.num3),
            ],
          ),
          const SizedBox(height: 10),
          _buildDigitRow(
            controller: controller,
            items: const <(String, TvButton)>[
              ('4', TvButton.num4),
              ('5', TvButton.num5),
              ('6', TvButton.num6),
            ],
          ),
          const SizedBox(height: 10),
          _buildDigitRow(
            controller: controller,
            items: const <(String, TvButton)>[
              ('7', TvButton.num7),
              ('8', TvButton.num8),
              ('9', TvButton.num9),
            ],
          ),
          const SizedBox(height: 10),

          // Bottom row: Dash / 0 / List.
          Row(
            children: <Widget>[
              Expanded(
                child: _NumpadActionKey(
                  key: const Key('numpad_dash'),
                  semanticLabel: 'Dash',
                  onPressed: () => controller.pressButton(TvButton.dash),
                  child: Text(
                    '–',
                    style: AppColors.tabular(
                      const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumpadDigitKey(
                  key: const Key('numpad_0'),
                  digit: '0',
                  onPressed: () => controller.pressButton(TvButton.num0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumpadActionKey(
                  key: const Key('numpad_list'),
                  semanticLabel: 'Channel list',
                  onPressed: () => controller.pressButton(TvButton.list),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.format_list_bulleted_rounded,
                        size: 20,
                        color: AppColors.textPrimary,
                      ),
                      SizedBox(height: 2),
                      Text(
                        'LIST',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.0,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Utility footer: Backspace + Enter.
          Row(
            children: <Widget>[
              Expanded(
                child: TactileButton(
                  key: const Key('numpad_backspace'),
                  semanticLabel: 'Backspace',
                  height: 50,
                  borderRadius: BorderRadius.circular(14),
                  backgroundColor: AppColors.elevated,
                  onRepeat: () => controller.backspace(),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.backspace_outlined,
                        size: 18,
                        color: AppColors.textPrimary,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'DELETE',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.9,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TactileButton(
                  key: const Key('numpad_enter'),
                  semanticLabel: 'Confirm channel',
                  height: 50,
                  borderRadius: BorderRadius.circular(14),
                  isActive: true,
                  activeColor: accent,
                  onPressed: () => controller.pressButton(TvButton.enter),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.keyboard_return_rounded,
                        size: 18,
                        color: accent,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'ENTER',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDigitRow({
    required RemoteController controller,
    required List<(String, TvButton)> items,
  }) {
    return Row(
      children: <Widget>[
        for (int i = 0; i < items.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _NumpadDigitKey(
              key: Key('numpad_${items[i].$1}'),
              digit: items[i].$1,
              onPressed: () => controller.pressButton(items[i].$2),
            ),
          ),
        ],
      ],
    );
  }
}

class _NumpadDigitKey extends StatelessWidget {
  const _NumpadDigitKey({
    super.key,
    required this.digit,
    required this.onPressed,
  });

  final String digit;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TactileButton(
      semanticLabel: 'Number $digit',
      height: 56,
      borderRadius: BorderRadius.circular(16),
      onPressed: onPressed,
      child: Text(
        digit,
        style: AppColors.tabular(
          const TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _NumpadActionKey extends StatelessWidget {
  const _NumpadActionKey({
    super.key,
    required this.semanticLabel,
    required this.onPressed,
    required this.child,
  });

  final String semanticLabel;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TactileButton(
      semanticLabel: semanticLabel,
      height: 56,
      borderRadius: BorderRadius.circular(16),
      onPressed: onPressed,
      child: child,
    );
  }
}
