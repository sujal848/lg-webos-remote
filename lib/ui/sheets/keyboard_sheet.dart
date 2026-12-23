import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

/// Opens the live TV keyboard bottom sheet bound to [RemoteController].
Future<void> showKeyboardSheet(BuildContext context) {
  final controller = context.read<RemoteController>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => ChangeNotifierProvider<RemoteController>.value(
      value: controller,
      child: const _KeyboardSheetContent(),
    ),
  );
}

class _KeyboardSheetContent extends StatefulWidget {
  const _KeyboardSheetContent();

  @override
  State<_KeyboardSheetContent> createState() => _KeyboardSheetContentState();
}

class _KeyboardSheetContentState extends State<_KeyboardSheetContent> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _replaceMode = false;
  String _lastSyncedText = '';
  Future<void> _sendQueue = Future<void>.value();

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _sendQueue.then((_) => action()).catchError((Object _) {});
    _sendQueue = next;
    return next;
  }

  void _handleTextChanged(RemoteController controller, String next) {
    if (_replaceMode) {
      setState(() {});
      return;
    }

    if (next == _lastSyncedText) {
      return;
    }

    if (next.startsWith(_lastSyncedText)) {
      final delta = next.substring(_lastSyncedText.length);
      _lastSyncedText = next;
      _enqueue(() => controller.sendText(delta, replace: false));
    } else if (_lastSyncedText.startsWith(next)) {
      final removed = _lastSyncedText.substring(next.length);
      final deleteCount = removed.runes.length;
      _lastSyncedText = next;
      if (deleteCount > 0) {
        _enqueue(() => controller.backspace(count: deleteCount));
      }
    } else {
      _lastSyncedText = next;
      _enqueue(() => controller.sendText(next, replace: true));
    }
    setState(() {});
  }

  Future<void> _sendFullReplace(RemoteController controller) {
    final text = _textController.text;
    _lastSyncedText = text;
    return _enqueue(() => controller.sendText(text, replace: true));
  }

  Future<void> _handleClear(RemoteController controller) async {
    _textController.clear();
    _lastSyncedText = '';
    setState(() {});
    await _enqueue(() => controller.sendText('', replace: true));
    if (mounted) {
      _focusNode.requestFocus();
    }
  }

  Future<void> _handleBackspace(RemoteController controller) async {
    final current = _textController.text;
    if (current.isNotEmpty) {
      final runes = current.runes.toList();
      runes.removeLast();
      final updated = String.fromCharCodes(runes);
      _textController.value = TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: updated.length),
      );
      if (!_replaceMode) {
        _lastSyncedText = updated;
      }
      setState(() {});
    }
    if (!_replaceMode) {
      await _enqueue(() => controller.backspace(count: 1));
    }
  }

  Future<void> _handleEnter(RemoteController controller) async {
    if (_replaceMode && _textController.text.isNotEmpty) {
      await _sendFullReplace(controller);
    }
    await _enqueue(controller.sendEnter);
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
                    Icon(Icons.keyboard_rounded, color: accent, size: 22),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'TV Keyboard',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Close keyboard',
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
                Text(
                  _replaceMode
                      ? 'Type your text, then tap Send to replace the TV input.'
                      : 'Characters sync live to the focused input on your TV.',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 14),
                Semantics(
                  textField: true,
                  label: 'TV keyboard input',
                  child: TextField(
                    key: const Key('keyboard_sheet_input'),
                    controller: _textController,
                    focusNode: _focusNode,
                    autofocus: true,
                    textInputAction: TextInputAction.send,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                    ),
                    cursorColor: accent,
                    decoration: InputDecoration(
                      hintText: 'Search movies, type passwords, or URLs…',
                      hintStyle: const TextStyle(
                        color: AppColors.textSecondary,
                      ),
                      filled: true,
                      fillColor: AppColors.background,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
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
                    onChanged: (value) => _handleTextChanged(controller, value),
                    onSubmitted: (_) => _handleEnter(controller),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.elevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SwitchListTile(
                    key: const Key('keyboard_replace_toggle'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    dense: true,
                    activeColor: accent,
                    title: const Text(
                      'Send as Full Replace',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: const Text(
                      'Overwrites the TV field instead of streaming keys',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    value: _replaceMode,
                    onChanged: (enabled) {
                      setState(() => _replaceMode = enabled);
                    },
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _SheetActionButton(
                        key: const Key('keyboard_clear_button'),
                        icon: Icons.clear_all_rounded,
                        label: 'Clear',
                        onPressed: () => _handleClear(controller),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SheetActionButton(
                        key: const Key('keyboard_backspace_button'),
                        icon: Icons.backspace_outlined,
                        label: 'Backspace',
                        onPressed: () => _handleBackspace(controller),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_replaceMode) ...[
                      Expanded(
                        child: _SheetActionButton(
                          key: const Key('keyboard_send_replace_button'),
                          icon: Icons.send_rounded,
                          label: 'Send',
                          accent: accent,
                          filled: true,
                          onPressed: () => _sendFullReplace(controller),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: _SheetActionButton(
                        key: const Key('keyboard_enter_button'),
                        icon: Icons.keyboard_return_rounded,
                        label: 'Enter',
                        accent: accent,
                        filled: !_replaceMode,
                        onPressed: () => _handleEnter(controller),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetActionButton extends StatelessWidget {
  const _SheetActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.accent,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? accent;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final bgColor = filled && accent != null ? accent! : AppColors.elevated;
    final fgColor = filled ? AppColors.background : AppColors.textPrimary;

    return Semantics(
      button: true,
      label: label,
      child: SizedBox(
        height: 48,
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: filled && accent != null ? accent! : AppColors.border,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: fgColor),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fgColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
