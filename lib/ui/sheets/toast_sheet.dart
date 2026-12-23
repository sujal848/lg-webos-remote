import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

/// Preset messages displayed in the TV notification toast sheet.
const List<String> _presetToastMessages = <String>[
  'Dinner is ready!',
  'Volume down please',
  'Pause for a minute',
  'Time for bed soon',
  'Check your phone',
  'Movie starting now!',
];

/// Opens the quick TV message / toast bottom sheet.
Future<void> showToastSheet(BuildContext context) {
  final controller = context.read<RemoteController>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => ChangeNotifierProvider<RemoteController>.value(
      value: controller,
      child: const _ToastSheetContent(),
    ),
  );
}

class _ToastSheetContent extends StatefulWidget {
  const _ToastSheetContent();

  @override
  State<_ToastSheetContent> createState() => _ToastSheetContentState();
}

class _ToastSheetContentState extends State<_ToastSheetContent> {
  final TextEditingController _messageController = TextEditingController();
  bool _sending = false;
  String? _errorText;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _send(RemoteController controller, String rawMessage) async {
    final message = rawMessage.trim();
    if (message.isEmpty) {
      setState(() => _errorText = 'Enter a message to display on the TV.');
      return;
    }

    setState(() {
      _sending = true;
      _errorText = null;
    });

    try {
      await controller.sendToast(message);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RemoteController>();
    final accent = accentColorFor(controller.settings.accentPreset);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: AppColors.border),
            left: BorderSide(color: AppColors.border),
            right: BorderSide(color: AppColors.border),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.chat_bubble_outline_rounded, color: accent, size: 22),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'TV Message',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Close TV message sheet',
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Displays a quick notification toast on your LG TV screen.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _presetToastMessages.map((preset) {
                    return Semantics(
                      button: true,
                      label: 'Send message: $preset',
                      child: InkWell(
                        onTap: _sending ? null : () => _send(controller, preset),
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.elevated,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.send_rounded, size: 14, color: accent),
                              const SizedBox(width: 6),
                              Text(
                                preset,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('toast_sheet_input'),
                  controller: _messageController,
                  maxLength: 120,
                  textInputAction: TextInputAction.send,
                  cursorColor: accent,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Write a custom message…',
                    hintStyle: const TextStyle(color: AppColors.textSecondary),
                    errorText: _errorText,
                    filled: true,
                    fillColor: AppColors.background,
                    counterStyle: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: accent, width: 1.5),
                    ),
                  ),
                  onChanged: (_) {
                    if (_errorText != null) {
                      setState(() => _errorText = null);
                    }
                  },
                  onSubmitted: (value) => _send(controller, value),
                ),
                const SizedBox(height: 10),
                Semantics(
                  button: true,
                  label: 'Send custom message to TV',
                  child: SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      key: const Key('toast_sheet_send_button'),
                      onPressed: _sending
                          ? null
                          : () => _send(controller, _messageController.text),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: AppColors.background,
                        disabledBackgroundColor: accent.withOpacity(0.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.background,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                      label: Text(
                        _sending ? 'Sending…' : 'Show on TV',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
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
