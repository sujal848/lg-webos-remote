import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/protocol/wake_on_lan.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/screens/infrared_screen.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

/// Welcoming OLED setup screen for discovering, manually pairing, or trying Demo Mode.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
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

class _OnboardingScreenState extends State<OnboardingScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _macController = TextEditingController();
  bool _useTls = true;
  bool _connecting = false;
  String? _formError;

  @override
  void dispose() {
    _nameController.dispose();
    _ipController.dispose();
    _macController.dispose();
    super.dispose();
  }

  Future<void> _connectManually(RemoteController controller) async {
    final ip = _ipController.text.trim();
    final name = _nameController.text.trim();
    final mac = _macController.text.trim();

    if (ip.isEmpty) {
      setState(() => _formError = 'Enter your LG TV IP address.');
      return;
    }
    if (!_isValidHostOrIp(ip)) {
      setState(
        () => _formError =
            'Enter a valid IP or hostname (no http:// or :port).',
      );
      return;
    }
    if (mac.isNotEmpty && !WakeOnLan.isValidMac(mac)) {
      setState(
        () => _formError = 'MAC format should be AA:BB:CC:DD:EE:FF.',
      );
      return;
    }

    setState(() {
      _formError = null;
      _connecting = true;
    });

    try {
      await controller.addAndConnectDevice(
        name: name.isEmpty ? 'LG webOS TV ($ip)' : name,
        ip: ip,
        macAddress: mac.isEmpty ? null : mac,
        useTls: _useTls,
      );
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RemoteController>();
    final accent = accentColorFor(controller.settings.accentPreset);
    final discovered = controller.discoveredDevices;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.keyGradient,
                  border: Border.all(color: accent.withOpacity(0.55), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withOpacity(0.28),
                      blurRadius: 28,
                    ),
                  ],
                ),
                child: Icon(
                  Icons.settings_remote_rounded,
                  color: accent,
                  size: 34,
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'PulseRemote',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: accent.withOpacity(0.45)),
                ),
                child: Text(
                  'Direct Wi-Fi · No PC or IR required',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Pair directly with any LG webOS TV on your Wi-Fi network with full Magic Remote touchpad support.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            const InfraredButton(),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('onboarding_demo_button'),
                onPressed: () => controller.enableDemoMode(true),
                icon: const Icon(Icons.play_circle_outline_rounded, size: 22),
                label: const Text('Try Demo Mode'),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'No TV nearby? Test every button, trackpad, macro & app instantly.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.radar_rounded, color: accent, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Auto-Discover on Wi-Fi',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Scans your local network for LG webOS TVs using SSDP.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('onboarding_scan_button'),
                      onPressed: controller.isDiscovering
                          ? null
                          : controller.discoverTvs,
                      icon: controller.isDiscovering
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: accent,
                              ),
                            )
                          : Icon(Icons.search_rounded, color: accent),
                      label: Text(
                        controller.isDiscovering
                            ? 'Scanning for TVs…'
                            : 'Find My TV',
                        style: TextStyle(
                          color: controller.isDiscovering
                              ? AppColors.textSecondary
                              : accent,
                        ),
                      ),
                    ),
                  ),
                  if (discovered.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ...discovered.map((tv) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.elevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.tv_rounded, color: accent),
                              const SizedBox(width: 10),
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
                                onPressed: () => controller.addAndConnectDevice(
                                  name: tv.name,
                                  ip: tv.ip,
                                  macAddress: tv.macHint,
                                  useTls: tv.prefersTls,
                                ),
                                child: const Text('Pair'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Connect Manually by IP',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('onboarding_ip_input'),
                    controller: _ipController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'TV IP Address',
                      hintText: '192.168.1.50',
                    ),
                    onChanged: (_) {
                      if (_formError != null) {
                        setState(() => _formError = null);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('onboarding_name_input'),
                    controller: _nameController,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'TV Name (optional)',
                      hintText: 'Bedroom LG TV',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('onboarding_mac_input'),
                    controller: _macController,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'MAC Address (optional, Wake-on-LAN)',
                      hintText: 'AA:BB:CC:DD:EE:FF',
                    ),
                    onChanged: (_) {
                      if (_formError != null) {
                        setState(() => _formError = null);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Use Secure TLS (wss://:3001)',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: const Text(
                      'Disable only if pairing fails on very old webOS',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                    value: _useTls,
                    onChanged: (enabled) => setState(() => _useTls = enabled),
                  ),
                  if (_formError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _formError!,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      key: const Key('onboarding_connect_button'),
                      onPressed: _connecting
                          ? null
                          : () => _connectManually(controller),
                      icon: _connecting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.background,
                              ),
                            )
                          : const Icon(Icons.link_rounded, size: 18),
                      label: Text(_connecting ? 'Connecting…' : 'Connect TV'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: const ExpansionTile(
                shape: Border(),
                collapsedShape: Border(),
                leading: Icon(
                  Icons.checklist_rounded,
                  color: AppColors.textSecondary,
                ),
                title: Text(
                  'LG TV Settings Checklist',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Required for new & older webOS TVs',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  _ChecklistItem(
                    number: '1',
                    title: 'Turn on LG Connect Apps',
                    detail: 'webOS 22–24: Settings → General → Devices → External '
                        'Devices → LG Connect Apps → On.\n'
                        'Older webOS (3–6): Settings → Network → LG Connect Apps → On.',
                  ),
                  SizedBox(height: 10),
                  _ChecklistItem(
                    number: '2',
                    title: 'Turn on Mobile TV On (for Wake-on-LAN)',
                    detail: 'Settings → General → Devices → External Devices → '
                        'TV On With Mobile → Turn on via Wi-Fi → On.',
                  ),
                  SizedBox(height: 10),
                  _ChecklistItem(
                    number: '3',
                    title: 'Accept the pairing popup on your TV',
                    detail: 'Tap "Yes" using your physical remote the first time '
                        'PulseRemote connects. Your key is stored securely.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistItem extends StatelessWidget {
  const _ChecklistItem({
    required this.number,
    required this.title,
    required this.detail,
  });

  final String number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.elevated,
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            number,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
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
              const SizedBox(height: 2),
              Text(
                detail,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
