import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/core/protocol/wake_on_lan.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/screens/infrared_screen.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

String _accentLabel(AccentPreset preset) {
  switch (preset) {
    case AccentPreset.cyan:
      return 'Cyan';
    case AccentPreset.emerald:
      return 'Emerald';
    case AccentPreset.amber:
      return 'Amber';
    case AccentPreset.violet:
      return 'Violet';
  }
}

/// Manages saved TVs, discovery, remote controls, accent theme, PIN lock, and demo mode.
class SettingsDevicesScreen extends StatefulWidget {
  const SettingsDevicesScreen({super.key});

  @override
  State<SettingsDevicesScreen> createState() => _SettingsDevicesScreenState();
}

class _SettingsDevicesScreenState extends State<SettingsDevicesScreen> {
  Future<void> _showDiscoverSheet(
    BuildContext context,
    RemoteController controller,
  ) {
    controller.discoverTvs();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => ChangeNotifierProvider<RemoteController>.value(
        value: controller,
        child: const _DiscoverTvsSheet(),
      ),
    );
  }

  Future<void> _showAddByIpDialog(
    BuildContext context,
    RemoteController controller,
  ) async {
    final result = await showDialog<_AddTvFormResult>(
      context: context,
      builder: (dialogContext) => const _AddByIpDialog(),
    );
    if (result != null) {
      await controller.addAndConnectDevice(
        name: result.name,
        ip: result.ip,
        macAddress: result.macAddress,
        useTls: result.useTls,
      );
    }
  }

  Future<void> _showRenameDialog(
    BuildContext context,
    RemoteController controller,
    TvDevice device,
  ) async {
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _RenameTvDialog(initialName: device.name),
    );
    if (updated != null && updated.isNotEmpty) {
      await controller.renameDevice(device.id, updated);
    }
  }

  Future<void> _showMacDialog(
    BuildContext context,
    RemoteController controller,
    TvDevice device,
  ) async {
    final result = await showDialog<_MacEditResult>(
      context: context,
      builder: (dialogContext) => _EditMacDialog(
        initialMac: device.macAddress ?? '',
      ),
    );
    if (result != null) {
      await controller.updateDeviceMac(device.id, result.macAddress);
    }
  }

  Future<void> _confirmDeleteDevice(
    BuildContext context,
    RemoteController controller,
    TvDevice device,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove TV?'),
        content: Text(
          'Forget "${device.name}" (${device.ip}) and its saved pairing key?',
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await controller.removeDevice(device.id);
    }
  }

  Future<void> _showSetPinDialog(
    BuildContext context,
    RemoteController controller, {
    required bool isChanging,
  }) async {
    final newPin = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _SetPinDialog(isChanging: isChanging),
    );
    if (newPin != null) {
      await controller.setPin(newPin);
    }
  }

  Future<void> _confirmRemovePin(
    BuildContext context,
    RemoteController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove PIN Lock?'),
        content: const Text(
          'PulseRemote will open directly without asking for a PIN.',
          style: TextStyle(color: AppColors.textSecondary),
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.setPin(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RemoteController>();
    final settings = controller.settings;
    final accent = accentColorFor(settings.accentPreset);
    final devices = controller.devices;
    final activeId = controller.activeDevice?.id;
    final hasPin = settings.pinHash != null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Settings & TVs'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _SettingsSectionHeader(title: 'SAVED TVS'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    key: const Key('settings_discover_button'),
                    onPressed: () => _showDiscoverSheet(context, controller),
                    icon: const Icon(Icons.radar_rounded, size: 18),
                    label: const Text('Discover TVs'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    key: const Key('settings_add_ip_button'),
                    onPressed: () => _showAddByIpDialog(context, controller),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add by IP'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const InfraredButton(),
          if (devices.isEmpty)
            const _Panel(
              child: Text(
                'No saved TVs yet. Scan your Wi-Fi or enter your LG TV IP address.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            )
          else
            ...devices.map((device) {
              final isActive = device.id == activeId;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SavedTvCard(
                  device: device,
                  isActive: isActive,
                  accent: accent,
                  onSelect: () => controller.selectDevice(device.id),
                  onRename: () => _showRenameDialog(context, controller, device),
                  onEditMac: () => _showMacDialog(context, controller, device),
                  onWake: () => controller.wakeTv(deviceId: device.id),
                  onDelete: () =>
                      _confirmDeleteDevice(context, controller, device),
                ),
              );
            }),
          const SizedBox(height: 20),
          const _SettingsSectionHeader(title: 'CONTROLS'),
          const SizedBox(height: 10),
          _Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pointer Sensitivity',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Adjust Magic Remote cursor speed',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${settings.pointerSensitivity.toStringAsFixed(1)}x',
                      key: const Key('settings_sensitivity_value'),
                      style: AppColors.tabular(
                        TextStyle(
                          color: accent,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Slider(
                  key: const Key('settings_sensitivity_slider'),
                  min: 0.5,
                  max: 3.0,
                  divisions: 25,
                  value: settings.pointerSensitivity.clamp(0.5, 3.0),
                  onChanged: (value) => controller.updateSettings(
                    settings.copyWith(pointerSensitivity: value),
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Haptic Feedback',
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 15),
                  ),
                  subtitle: const Text(
                    'Crisp vibration on button presses',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  value: settings.hapticsEnabled,
                  onChanged: (enabled) => controller.updateSettings(
                    settings.copyWith(hapticsEnabled: enabled),
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Hardware Volume Buttons',
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 15),
                  ),
                  subtitle: const Text(
                    'Use phone volume keys to control TV sound',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  value: settings.hardwareVolumeEnabled,
                  onChanged: (enabled) => controller.updateSettings(
                    settings.copyWith(hardwareVolumeEnabled: enabled),
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Auto-Reconnect',
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 15),
                  ),
                  subtitle: const Text(
                    'Reconnect automatically when the TV wakes up',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  value: settings.autoReconnect,
                  onChanged: (enabled) => controller.updateSettings(
                    settings.copyWith(autoReconnect: enabled),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SettingsSectionHeader(title: 'APPEARANCE'),
          const SizedBox(height: 10),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Accent Glow Color',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: AccentPreset.values.map((preset) {
                    final swatch = accentColorFor(preset);
                    final selected = settings.accentPreset == preset;
                    final isLast = preset == AccentPreset.values.last;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: isLast ? 0 : 8),
                        child: TactileButton(
                          key: Key('accent_swatch_${preset.name}'),
                          semanticLabel: 'Use ${_accentLabel(preset)} accent',
                          isActive: selected,
                          activeColor: swatch,
                          height: 62,
                          borderRadius: BorderRadius.circular(14),
                          onPressed: () => controller.updateSettings(
                            settings.copyWith(accentPreset: preset),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: swatch,
                                  boxShadow: [
                                    BoxShadow(
                                      color: swatch.withOpacity(0.55),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                                child: selected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: AppColors.background,
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _accentLabel(preset),
                                style: TextStyle(
                                  color: selected
                                      ? swatch
                                      : AppColors.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SettingsSectionHeader(title: 'SECURITY'),
          const SizedBox(height: 10),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      hasPin ? Icons.lock_rounded : Icons.lock_open_rounded,
                      color: hasPin ? accent : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasPin ? 'PIN Lock Active' : 'No PIN Lock',
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            hasPin
                                ? 'Requires 4-digit PIN when opening the app'
                                : 'Protect TV controls from accidental taps',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (!hasPin)
                  ElevatedButton.icon(
                    key: const Key('settings_set_pin_button'),
                    onPressed: () => _showSetPinDialog(
                      context,
                      controller,
                      isChanging: false,
                    ),
                    icon: const Icon(Icons.pin_rounded, size: 18),
                    label: const Text('Set 4-Digit PIN'),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _showSetPinDialog(
                          context,
                          controller,
                          isChanging: true,
                        ),
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: const Text('Change PIN'),
                      ),
                      OutlinedButton.icon(
                        onPressed: controller.lockApp,
                        icon: const Icon(Icons.lock_rounded, size: 16),
                        label: const Text('Lock Now'),
                      ),
                      TextButton.icon(
                        onPressed: () => _confirmRemovePin(context, controller),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.danger,
                        ),
                        icon: const Icon(Icons.delete_outline_rounded, size: 16),
                        label: const Text('Remove PIN'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SettingsSectionHeader(title: 'DEMO MODE'),
          const SizedBox(height: 10),
          _Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SwitchListTile(
              key: const Key('settings_demo_mode_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Demo Mode (Simulated LG TV)',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: const Text(
                'Explore every screen and feature without a physical TV',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              value: controller.isDemoMode,
              onChanged: (enabled) => controller.enableDemoMode(enabled),
            ),
          ),
          const SizedBox(height: 20),
          const _SettingsSectionHeader(title: 'TROUBLESHOOTING GUIDE'),
          const SizedBox(height: 10),
          const _Panel(
            padding: EdgeInsets.zero,
            child: _TroubleshootingTile(),
          ),
        ],
      ),
    );
  }
}

class _SavedTvCard extends StatelessWidget {
  const _SavedTvCard({
    required this.device,
    required this.isActive,
    required this.accent,
    required this.onSelect,
    required this.onRename,
    required this.onEditMac,
    required this.onWake,
    required this.onDelete,
  });

  final TvDevice device;
  final bool isActive;
  final Color accent;
  final VoidCallback onSelect;
  final VoidCallback onRename;
  final VoidCallback onEditMac;
  final VoidCallback onWake;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isActive,
      label: '${device.name} at ${device.ip}',
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          decoration: BoxDecoration(
            color: isActive ? accent.withOpacity(0.1) : AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isActive ? accent : AppColors.border,
              width: isActive ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isActive ? accent.withOpacity(0.18) : AppColors.elevated,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.tv_rounded,
                  color: isActive ? accent : AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            device.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withOpacity(0.22),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'ACTIVE',
                              style: TextStyle(
                                color: accent,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${device.ip}:${device.port} · ${device.useTls ? 'TLS' : 'WS'}',
                      style: AppColors.tabular(
                        const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      device.macAddress != null && device.macAddress!.isNotEmpty
                          ? 'MAC: ${device.macAddress}'
                          : 'No MAC set (add for Wake-on-LAN)',
                      style: TextStyle(
                        color: device.macAddress != null
                            ? AppColors.textSecondary
                            : AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                color: AppColors.elevated,
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppColors.textSecondary,
                ),
                onSelected: (choice) {
                  switch (choice) {
                    case 'rename':
                      onRename();
                      break;
                    case 'mac':
                      onEditMac();
                      break;
                    case 'wake':
                      onWake();
                      break;
                    case 'delete':
                      onDelete();
                      break;
                  }
                },
                itemBuilder: (_) => const <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                    value: 'rename',
                    child: Text('Rename TV'),
                  ),
                  PopupMenuItem<String>(
                    value: 'mac',
                    child: Text('Edit MAC Address'),
                  ),
                  PopupMenuItem<String>(
                    value: 'wake',
                    child: Text('Send Wake-on-LAN'),
                  ),
                  PopupMenuItem<String>(
                    value: 'delete',
                    child: Text(
                      'Remove TV',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoverTvsSheet extends StatelessWidget {
  const _DiscoverTvsSheet();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RemoteController>();
    final accent = accentColorFor(controller.settings.accentPreset);
    final discovered = controller.discoveredDevices;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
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
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.radar_rounded, color: accent),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Discover LG TVs',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed:
                        controller.isDiscovering ? null : controller.discoverTvs,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Scan'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (controller.isDiscovering)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Scanning Wi-Fi via SSDP…',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              if (!controller.isDiscovering && discovered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No LG webOS TVs responded yet.\nMake sure your TV is on the same Wi-Fi and LG Connect Apps is enabled.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
              if (discovered.isNotEmpty)
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: discovered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final tv = discovered[index];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.elevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.tv_rounded, color: accent),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tv.name,
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    tv.model != null
                                        ? '${tv.ip} · ${tv.model}'
                                        : tv.ip,
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ElevatedButton(
                              onPressed: () {
                                unawaited(
                                  controller.addAndConnectDevice(
                                    name: tv.name,
                                    ip: tv.ip,
                                    macAddress: tv.macHint,
                                    useTls: tv.prefersTls,
                                  ),
                                );
                                Navigator.of(context).pop();
                              },
                              child: const Text('Pair'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TroubleshootingTile extends StatelessWidget {
  const _TroubleshootingTile();

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: const _TroubleshootingContent(),
    );
  }
}

class _TroubleshootingContent extends StatelessWidget {
  const _TroubleshootingContent();

  @override
  Widget build(BuildContext context) {
    return const ExpansionTile(
      shape: Border(),
      collapsedShape: Border(),
      leading: Icon(Icons.help_outline_rounded, color: AppColors.textSecondary),
      title: Text(
        'LG Connect Apps & Mobile TV On',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        'Setup paths for new & older webOS TVs',
        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
      ),
      childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        _GuideBullet(
          title: 'Enable LG Connect Apps (Pairing)',
          body: 'webOS 22–24: Settings → General → Devices → External Devices → '
              'LG Connect Apps → On.\n'
              'Older webOS (3–6): Settings → Network → LG Connect Apps → On.',
        ),
        SizedBox(height: 10),
        _GuideBullet(
          title: 'Enable Mobile TV On (Wake-on-LAN)',
          body: 'Settings → General → Devices → External Devices → TV On With Mobile '
              '→ Turn on via Wi-Fi → On. Add your TV MAC address above.',
        ),
        SizedBox(height: 10),
        _GuideBullet(
          title: 'Same Wi-Fi Network',
          body: 'Disable Guest Wi-Fi or AP isolation on your router so your phone '
              'can reach ports 3000/3001 and UDP 1900 directly.',
        ),
      ],
    );
  }
}

class _GuideBullet extends StatelessWidget {
  const _GuideBullet({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          body,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader({required this.title});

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

class _AddTvFormResult {
  const _AddTvFormResult({
    required this.name,
    required this.ip,
    required this.macAddress,
    required this.useTls,
  });

  final String name;
  final String ip;
  final String? macAddress;
  final bool useTls;
}

class _AddByIpDialog extends StatefulWidget {
  const _AddByIpDialog();

  @override
  State<_AddByIpDialog> createState() => _AddByIpDialogState();
}

final RegExp _hostnamePattern = RegExp(
  r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?'
  r'(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$',
);
final RegExp _allNumericHostPattern = RegExp(r'^[0-9.]+$');

bool _isValidHostOrIp(String raw) {
  if (raw.isEmpty ||
      raw.contains('://') ||
      raw.contains('/') ||
      RegExp(r'\s').hasMatch(raw)) {
    return false;
  }
  if (InternetAddress.tryParse(raw) != null) {
    return true;
  }
  if (raw.contains(':') || _allNumericHostPattern.hasMatch(raw)) {
    return false;
  }
  return _hostnamePattern.hasMatch(raw);
}

class _AddByIpDialogState extends State<_AddByIpDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _macController = TextEditingController();
  bool _useTls = true;
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    _ipController.dispose();
    _macController.dispose();
    super.dispose();
  }

  void _submit() {
    final ip = _ipController.text.trim();
    final name = _nameController.text.trim();
    final mac = _macController.text.trim();
    if (ip.isEmpty) {
      setState(() => _errorText = 'Enter the TV IP address.');
      return;
    }
    if (!_isValidHostOrIp(ip)) {
      setState(
        () => _errorText =
            'Enter a valid IP or hostname (no http:// or :port).',
      );
      return;
    }
    if (mac.isNotEmpty && !WakeOnLan.isValidMac(mac)) {
      setState(() => _errorText = 'MAC format should be AA:BB:CC:DD:EE:FF.');
      return;
    }
    Navigator.of(context).pop(
      _AddTvFormResult(
        name: name.isEmpty ? 'LG webOS TV ($ip)' : name,
        ip: ip,
        macAddress: mac.isEmpty ? null : mac,
        useTls: _useTls,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add TV by IP'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameController,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'TV Name (optional)',
                hintText: 'Living Room LG TV',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ipController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'IP Address',
                hintText: '192.168.1.50',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _macController,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'MAC Address (optional, for Wake-on-LAN)',
                hintText: 'AA:BB:CC:DD:EE:FF',
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Use Secure TLS (wss://:3001)',
                style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
              ),
              subtitle: const Text(
                'Recommended for modern webOS TVs',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
              value: _useTls,
              onChanged: (v) => setState(() => _useTls = v),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 6),
              Text(
                _errorText!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Connect'),
        ),
      ],
    );
  }
}

class _RenameTvDialog extends StatefulWidget {
  const _RenameTvDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameTvDialog> createState() => _RenameTvDialogState();
}

class _RenameTvDialogState extends State<_RenameTvDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final nextName = _controller.text.trim();
    if (nextName.isEmpty) {
      setState(() => _errorText = 'Name cannot be empty.');
      return;
    }
    Navigator.of(context).pop(nextName);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename TV'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: const TextStyle(color: AppColors.textPrimary),
        decoration: InputDecoration(
          labelText: 'TV Name',
          errorText: _errorText,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _MacEditResult {
  const _MacEditResult(this.macAddress);

  final String? macAddress;
}

class _EditMacDialog extends StatefulWidget {
  const _EditMacDialog({required this.initialMac});

  final String initialMac;

  @override
  State<_EditMacDialog> createState() => _EditMacDialogState();
}

class _EditMacDialogState extends State<_EditMacDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialMac);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final candidate = _controller.text.trim();
    if (candidate.isNotEmpty && !WakeOnLan.isValidMac(candidate)) {
      setState(
        () => _errorText = 'Enter a valid MAC (AA:BB:CC:DD:EE:FF).',
      );
      return;
    }
    Navigator.of(context).pop(
      _MacEditResult(candidate.isEmpty ? null : candidate),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Wake-on-LAN MAC'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Format: AA:BB:CC:DD:EE:FF (or leave empty to clear).',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: 'MAC Address',
              hintText: 'AA:BB:CC:DD:EE:FF',
              errorText: _errorText,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _SetPinDialog extends StatefulWidget {
  const _SetPinDialog({required this.isChanging});

  final bool isChanging;

  @override
  State<_SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends State<_SetPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _pinController.text;
    final confirm = _confirmController.text;
    if (pin.length != 4) {
      setState(() => _errorText = 'PIN must be 4 digits.');
      return;
    }
    if (pin != confirm) {
      setState(() => _errorText = 'PINs do not match.');
      return;
    }
    Navigator.of(context).pop(pin);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isChanging ? 'Change 4-Digit PIN' : 'Set 4-Digit PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _pinController,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
            ],
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: const InputDecoration(
              labelText: 'New 4-digit PIN',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmController,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
            ],
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: 'Confirm PIN',
              counterText: '',
              errorText: _errorText,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Save PIN'),
        ),
      ],
    );
  }
}
