import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

/// Maps a macro icon key to its Material icon glyph.
IconData macroIconFor(String iconName) {
  switch (iconName) {
    case 'movie':
      return Icons.movie_rounded;
    case 'music':
      return Icons.music_note_rounded;
    case 'tv':
      return Icons.live_tv_rounded;
    case 'game':
      return Icons.sports_esports_rounded;
    case 'moon':
      return Icons.nightlight_round;
    case 'bolt':
    default:
      return Icons.bolt_rounded;
  }
}

/// Supported icon names in order.
const List<String> kMacroIconNames = <String>[
  'movie',
  'music',
  'tv',
  'game',
  'moon',
  'bolt',
];

String _stepTypeLabel(MacroStepType type) {
  switch (type) {
    case MacroStepType.launchApp:
      return 'Launch App';
    case MacroStepType.switchInput:
      return 'Switch Input';
    case MacroStepType.setVolume:
      return 'Set Volume';
    case MacroStepType.setMute:
      return 'Set Mute';
    case MacroStepType.sendButton:
      return 'Press Button';
    case MacroStepType.screenOff:
      return 'Screen Off';
    case MacroStepType.toast:
      return 'Show TV Toast';
    case MacroStepType.delayMs:
      return 'Wait (ms)';
  }
}

String _defaultValueForStep(
  MacroStepType type,
  TvState tvState,
) {
  switch (type) {
    case MacroStepType.launchApp:
      return tvState.apps.isNotEmpty ? tvState.apps.first.id : '';
    case MacroStepType.switchInput:
      return tvState.inputs.isNotEmpty ? tvState.inputs.first.id : 'HDMI_1';
    case MacroStepType.setVolume:
      return '15';
    case MacroStepType.setMute:
      return 'true';
    case MacroStepType.sendButton:
      return TvButton.enter.name;
    case MacroStepType.screenOff:
      return 'true';
    case MacroStepType.toast:
      return 'Starting macro';
    case MacroStepType.delayMs:
      return '500';
  }
}

/// Opens the macro creator / editor bottom sheet.
Future<void> showMacroEditorSheet(
  BuildContext context, {
  RemoteMacro? existing,
}) {
  final controller = context.read<RemoteController>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => ChangeNotifierProvider<RemoteController>.value(
      value: controller,
      child: _MacroEditorContent(existing: existing),
    ),
  );
}

class _EditableStep {
  _EditableStep({
    required this.id,
    required this.type,
    required this.value,
  });

  final int id;
  MacroStepType type;
  String value;
}

class _MacroEditorContent extends StatefulWidget {
  const _MacroEditorContent({this.existing});

  final RemoteMacro? existing;

  @override
  State<_MacroEditorContent> createState() => _MacroEditorContentState();
}

class _MacroEditorContentState extends State<_MacroEditorContent> {
  final TextEditingController _nameController = TextEditingController();
  late String _iconName;
  late List<_EditableStep> _steps;
  int _nextStepId = 1;
  String? _validationError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController.text = existing?.name ?? '';
    _iconName = existing != null && kMacroIconNames.contains(existing.iconName)
        ? existing.iconName
        : 'bolt';
    _steps = existing != null
        ? existing.steps
            .map(
              (s) => _EditableStep(
                id: _nextStepId++,
                type: s.type,
                value: s.value,
              ),
            )
            .toList()
        : <_EditableStep>[
            _EditableStep(
              id: _nextStepId++,
              type: MacroStepType.setVolume,
              value: '18',
            ),
          ];
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _addStep(TvState tvState) {
    setState(() {
      _validationError = null;
      _steps.add(
        _EditableStep(
          id: _nextStepId++,
          type: MacroStepType.launchApp,
          value: _defaultValueForStep(MacroStepType.launchApp, tvState),
        ),
      );
    });
  }

  void _removeStep(int index) {
    setState(() {
      _validationError = null;
      _steps.removeAt(index);
    });
  }

  void _moveStep(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _steps.length) {
      return;
    }
    setState(() {
      final item = _steps.removeAt(index);
      _steps.insert(target, item);
    });
  }

  String? _validate() {
    if (_nameController.text.trim().isEmpty) {
      return 'Please enter a macro name.';
    }
    if (_steps.isEmpty) {
      return 'Add at least one action step.';
    }

    for (var i = 0; i < _steps.length; i++) {
      final step = _steps[i];
      final stepNumber = i + 1;
      final trimmed = step.value.trim();

      switch (step.type) {
        case MacroStepType.launchApp:
          if (trimmed.isEmpty) {
            return 'Step $stepNumber: choose or enter an app ID.';
          }
          break;
        case MacroStepType.switchInput:
          if (trimmed.isEmpty) {
            return 'Step $stepNumber: choose or enter an input ID.';
          }
          break;
        case MacroStepType.setVolume:
          final vol = int.tryParse(trimmed);
          if (vol == null || vol < 0 || vol > 100) {
            return 'Step $stepNumber: volume must be between 0 and 100.';
          }
          break;
        case MacroStepType.setMute:
        case MacroStepType.screenOff:
          if (trimmed != 'true' && trimmed != 'false') {
            return 'Step $stepNumber: choose On or Off.';
          }
          break;
        case MacroStepType.sendButton:
          final valid = TvButton.values.any((b) => b.name == trimmed);
          if (!valid) {
            return 'Step $stepNumber: select a valid remote button.';
          }
          break;
        case MacroStepType.toast:
          if (trimmed.isEmpty) {
            return 'Step $stepNumber: enter a toast message.';
          }
          break;
        case MacroStepType.delayMs:
          final ms = int.tryParse(trimmed);
          if (ms == null || ms < 0 || ms > 10000) {
            return 'Step $stepNumber: wait time must be 0–10000 ms.';
          }
          break;
      }
    }
    return null;
  }

  Future<void> _save(RemoteController controller) async {
    final error = _validate();
    if (error != null) {
      setState(() => _validationError = error);
      return;
    }

    setState(() {
      _saving = true;
      _validationError = null;
    });

    final macro = RemoteMacro(
      id: widget.existing?.id ??
          'macro_${DateTime.now().microsecondsSinceEpoch}',
      name: _nameController.text.trim(),
      iconName: _iconName,
      steps: _steps
          .map((s) => MacroStep(type: s.type, value: s.value.trim()))
          .toList(),
    );

    try {
      await controller.saveMacro(macro);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RemoteController>();
    final accent = accentColorFor(controller.settings.accentPreset);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(
                    children: [
                      Icon(macroIconFor(_iconName), color: accent, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.existing == null ? 'New Macro' : 'Edit Macro',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Close macro editor',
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
                ),
                const Divider(color: AppColors.border, height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: const Key('macro_name_input'),
                          controller: _nameController,
                          style: const TextStyle(color: AppColors.textPrimary),
                          cursorColor: accent,
                          decoration: InputDecoration(
                            labelText: 'Macro name',
                            labelStyle: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                            hintText: 'e.g. Movie Night',
                            hintStyle: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                            filled: true,
                            fillColor: AppColors.background,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide:
                                  const BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide:
                                  const BorderSide(color: AppColors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide:
                                  BorderSide(color: accent, width: 1.5),
                            ),
                          ),
                          onChanged: (_) {
                            if (_validationError != null) {
                              setState(() => _validationError = null);
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Icon',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: kMacroIconNames.map((name) {
                            final selected = _iconName == name;
                            return Semantics(
                              button: true,
                              selected: selected,
                              label: 'Select $name icon',
                              child: InkWell(
                                onTap: () => setState(() => _iconName = name),
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? accent.withOpacity(0.18)
                                        : AppColors.elevated,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          selected ? accent : AppColors.border,
                                      width: selected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Icon(
                                    macroIconFor(name),
                                    color: selected
                                        ? accent
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Action Steps',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              key: const Key('macro_add_step_button'),
                              onPressed: () => _addStep(controller.tvState),
                              icon: Icon(Icons.add_rounded, color: accent),
                              label: Text(
                                'Add Step',
                                style: TextStyle(
                                  color: accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_steps.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Text(
                              'No steps yet. Tap "Add Step" to build a sequence.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          )
                        else
                          ..._steps.asMap().entries.map((entry) {
                            final index = entry.key;
                            final step = entry.value;
                            return Padding(
                              key: ValueKey<int>(step.id),
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _MacroStepCard(
                                index: index,
                                totalCount: _steps.length,
                                step: step,
                                tvState: controller.tvState,
                                accent: accent,
                                onTypeChanged: (nextType) {
                                  setState(() {
                                    step.type = nextType;
                                    step.value = _defaultValueForStep(
                                      nextType,
                                      controller.tvState,
                                    );
                                    _validationError = null;
                                  });
                                },
                                onValueChanged: (nextValue) {
                                  setState(() {
                                    step.value = nextValue;
                                    _validationError = null;
                                  });
                                },
                                onMoveUp: () => _moveStep(index, -1),
                                onMoveDown: () => _moveStep(index, 1),
                                onRemove: () => _removeStep(index),
                              ),
                            );
                          }),
                        if (_validationError != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.danger.withOpacity(0.5),
                              ),
                            ),
                            child: Text(
                              _validationError!,
                              style: const TextStyle(
                                color: AppColors.danger,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const Divider(color: AppColors.border, height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: _saving
                                ? null
                                : () => Navigator.of(context).pop(),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              side: const BorderSide(color: AppColors.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            key: const Key('macro_save_button'),
                            onPressed:
                                _saving ? null : () => _save(controller),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: AppColors.background,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: Text(
                              widget.existing == null
                                  ? 'Save Macro'
                                  : 'Update Macro',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _MacroStepCard extends StatelessWidget {
  const _MacroStepCard({
    required this.index,
    required this.totalCount,
    required this.step,
    required this.tvState,
    required this.accent,
    required this.onTypeChanged,
    required this.onValueChanged,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final int index;
  final int totalCount;
  final _EditableStep step;
  final TvState tvState;
  final Color accent;
  final ValueChanged<MacroStepType> onTypeChanged;
  final ValueChanged<String> onValueChanged;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.elevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<MacroStepType>(
                    value: step.type,
                    dropdownColor: AppColors.elevated,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    items: MacroStepType.values
                        .map(
                          (type) => DropdownMenuItem<MacroStepType>(
                            value: type,
                            child: Text(_stepTypeLabel(type)),
                          ),
                        )
                        .toList(),
                    onChanged: (next) {
                      if (next != null) {
                        onTypeChanged(next);
                      }
                    },
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: 'Move step ${index + 1} up',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  padding: EdgeInsets.zero,
                  onPressed: index > 0 ? onMoveUp : null,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                  color: AppColors.textSecondary,
                ),
              ),
              Semantics(
                button: true,
                label: 'Move step ${index + 1} down',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  padding: EdgeInsets.zero,
                  onPressed: index < totalCount - 1 ? onMoveDown : null,
                  icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                  color: AppColors.textSecondary,
                ),
              ),
              Semantics(
                button: true,
                label: 'Remove step ${index + 1}',
                child: IconButton(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  padding: EdgeInsets.zero,
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  color: AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildValueControl(),
        ],
      ),
    );
  }

  Widget _buildValueControl() {
    switch (step.type) {
      case MacroStepType.launchApp:
        final apps = tvState.apps;
        if (apps.isNotEmpty) {
          final currentInApps = apps.any((a) => a.id == step.value);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                value: currentInApps ? step.value : null,
                dropdownColor: AppColors.surface,
                decoration: _fieldDecoration('Select TV app'),
                style: const TextStyle(color: AppColors.textPrimary),
                items: apps
                    .map(
                      (app) => DropdownMenuItem<String>(
                        value: app.id,
                        child: Text(
                          app.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (next) {
                  if (next != null) {
                    onValueChanged(next);
                  }
                },
              ),
              const SizedBox(height: 8),
              _StepTextField(
                stepKey: '${step.id}_${step.type.name}',
                initialValue: step.value,
                label: 'App ID',
                hint: 'e.g. netflix',
                onChanged: onValueChanged,
              ),
            ],
          );
        }
        return _StepTextField(
          stepKey: '${step.id}_${step.type.name}',
          initialValue: step.value,
          label: 'App ID',
          hint: 'e.g. netflix or youtube.leanback.v4',
          onChanged: onValueChanged,
        );

      case MacroStepType.switchInput:
        final inputs = tvState.inputs;
        if (inputs.isNotEmpty) {
          final currentInInputs = inputs.any((i) => i.id == step.value);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                value: currentInInputs ? step.value : null,
                dropdownColor: AppColors.surface,
                decoration: _fieldDecoration('Input source'),
                style: const TextStyle(color: AppColors.textPrimary),
                items: inputs
                    .map(
                      (input) => DropdownMenuItem<String>(
                        value: input.id,
                        child: Text(input.label),
                      ),
                    )
                    .toList(),
                onChanged: (next) {
                  if (next != null) {
                    onValueChanged(next);
                  }
                },
              ),
              if (!currentInInputs) ...[
                const SizedBox(height: 8),
                _StepTextField(
                  stepKey: '${step.id}_${step.type.name}',
                  initialValue: step.value,
                  label: 'Input ID',
                  hint: 'e.g. HDMI_1',
                  onChanged: onValueChanged,
                ),
              ],
            ],
          );
        }
        return _StepTextField(
          stepKey: '${step.id}_${step.type.name}',
          initialValue: step.value,
          label: 'Input ID',
          hint: 'e.g. HDMI_1',
          onChanged: onValueChanged,
        );

      case MacroStepType.setVolume:
        final currentVol = (int.tryParse(step.value) ?? 15).clamp(0, 100);
        return Row(
          children: [
            Expanded(
              child: Slider(
                value: currentVol.toDouble(),
                min: 0,
                max: 100,
                divisions: 100,
                activeColor: accent,
                inactiveColor: AppColors.border,
                onChanged: (v) => onValueChanged(v.round().toString()),
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                '$currentVol%',
                textAlign: TextAlign.end,
                style: AppColors.tabular(
                  TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        );

      case MacroStepType.setMute:
      case MacroStepType.screenOff:
        final isOn = step.value == 'true';
        final onLabel = step.type == MacroStepType.setMute ? 'Mute' : 'Off';
        final offLabel =
            step.type == MacroStepType.setMute ? 'Unmute' : 'Screen On';
        return Row(
          children: [
            Expanded(
              child: ChoiceChip(
                selected: isOn,
                label: Center(child: Text(onLabel)),
                selectedColor: accent.withOpacity(0.2),
                backgroundColor: AppColors.background,
                side: BorderSide(color: isOn ? accent : AppColors.border),
                labelStyle: TextStyle(
                  color: isOn ? accent : AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => onValueChanged('true'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                selected: !isOn,
                label: Center(child: Text(offLabel)),
                selectedColor: accent.withOpacity(0.2),
                backgroundColor: AppColors.background,
                side: BorderSide(color: !isOn ? accent : AppColors.border),
                labelStyle: TextStyle(
                  color: !isOn ? accent : AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => onValueChanged('false'),
              ),
            ),
          ],
        );

      case MacroStepType.sendButton:
        final matched = TvButton.values.any((b) => b.name == step.value)
            ? step.value
            : TvButton.enter.name;
        return DropdownButtonFormField<String>(
          value: matched,
          dropdownColor: AppColors.surface,
          decoration: _fieldDecoration('Remote button'),
          style: const TextStyle(color: AppColors.textPrimary),
          items: TvButton.values
              .map(
                (btn) => DropdownMenuItem<String>(
                  value: btn.name,
                  child: Text(btn.name.toUpperCase()),
                ),
              )
              .toList(),
          onChanged: (next) {
            if (next != null) {
              onValueChanged(next);
            }
          },
        );

      case MacroStepType.toast:
        return _StepTextField(
          stepKey: '${step.id}_${step.type.name}',
          initialValue: step.value,
          label: 'Toast message',
          hint: 'Message shown on TV',
          onChanged: onValueChanged,
        );

      case MacroStepType.delayMs:
        return _StepTextField(
          stepKey: '${step.id}_${step.type.name}',
          initialValue: step.value,
          label: 'Delay (milliseconds)',
          hint: 'e.g. 500',
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
          onChanged: onValueChanged,
        );
    }
  }

  InputDecoration _fieldDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppColors.textSecondary),
      filled: true,
      fillColor: AppColors.background,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    );
  }
}

class _StepTextField extends StatefulWidget {
  const _StepTextField({
    required this.stepKey,
    required this.initialValue,
    required this.label,
    required this.hint,
    required this.onChanged,
    this.keyboardType,
    this.inputFormatters,
  });

  final String stepKey;
  final String initialValue;
  final String label;
  final String hint;
  final ValueChanged<String> onChanged;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<_StepTextField> createState() => _StepTextFieldState();
}

class _StepTextFieldState extends State<_StepTextField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(covariant _StepTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stepKey != widget.stepKey ||
        (_controller.text != widget.initialValue &&
            oldWidget.initialValue != widget.initialValue)) {
      _controller.value = TextEditingValue(
        text: widget.initialValue,
        selection: TextSelection.collapsed(offset: widget.initialValue.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        labelStyle: const TextStyle(color: AppColors.textSecondary),
        hintStyle: const TextStyle(color: AppColors.textSecondary),
        filled: true,
        fillColor: AppColors.background,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
      onChanged: widget.onChanged,
    );
  }
}
