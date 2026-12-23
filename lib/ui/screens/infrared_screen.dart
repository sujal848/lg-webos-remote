import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/platform/infrared.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/dpad_widget.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

class InfraredButton extends StatelessWidget {
  const InfraredButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).platform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OutlinedButton.icon(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const _InfraredScreen()),
        ),
        icon: const Icon(Icons.settings_remote_outlined),
        label: const Text('Use IR remote'),
      ),
    );
  }
}

// Infrared is one-way. Keep Wi-Fi pairing, credentials and live TV state separate.
class _InfraredScreen extends StatefulWidget {
  const _InfraredScreen();

  @override
  State<_InfraredScreen> createState() => _InfraredScreenState();
}

class _InfraredScreenState extends State<_InfraredScreen> {
  Future<bool> _capability = Infrared.hasEmitter();
  bool _sending = false;

  Future<void> _send(IrKey key) async {
    // Never queue held buttons behind a slow transmitter.
    if (_sending || !mounted) return;
    _sending = true;
    try {
      await Infrared.send(key);
    } on PlatformException {
      _showError(
          'Could not send the IR command. Check the IR blaster and try again.');
    } on MissingPluginException {
      _showError('IR is unavailable on this device.');
    } finally {
      _sending = false;
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('LG infrared remote')),
      body: SafeArea(
        child: FutureBuilder<bool>(
          future: _capability,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.data != true) {
              return _unavailable(context, snapshot.hasError);
            }
            return _controls();
          },
        ),
      ),
    );
  }

  Widget _unavailable(BuildContext context, bool checkFailed) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            const Icon(Icons.settings_remote_outlined, size: 48),
            const SizedBox(height: 18),
            Text(
                checkFailed
                    ? 'Could not check IR hardware'
                    : 'No compatible IR blaster',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text(
              'This remote needs a built-in 38 kHz infrared transmitter. '
              'For Wi-Fi control, connect your phone and TV to the same home network and check the IP on the TV.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            if (checkFailed)
              TextButton(
                onPressed: () => setState(() {
                  _capability = Infrared.hasEmitter();
                }),
                child: const Text('Retry hardware check'),
              ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.wifi_rounded),
              label: const Text('Back to Wi-Fi controls'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            children: [
              const Text('Point the top of your phone at the TV.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              _row([
                _key(IrKey.power, 'Power', Icons.power_settings_new,
                    color: AppColors.danger),
                _key(IrKey.input, 'Input', Icons.input_rounded),
                _key(IrKey.settings, 'Settings', Icons.settings_outlined),
              ]),
              const SizedBox(height: 8),
              DpadWidget(
                size: 212,
                onDirection: (direction) => _send(switch (direction) {
                  TvButton.up => IrKey.up,
                  TvButton.down => IrKey.down,
                  TvButton.left => IrKey.left,
                  TvButton.right => IrKey.right,
                  _ => throw ArgumentError.value(direction),
                }),
                onOk: () => _send(IrKey.ok),
              ),
              const SizedBox(height: 16),
              _row([
                _key(IrKey.back, 'Back on TV', Icons.keyboard_return_rounded),
                _key(IrKey.home, 'Home', Icons.home_outlined),
                _key(IrKey.mute, 'Mute', Icons.volume_off_outlined),
              ]),
              _row([
                _key(IrKey.volumeDown, 'Volume down', Icons.volume_down_rounded,
                    repeat: true),
                _key(IrKey.volumeUp, 'Volume up', Icons.volume_up_rounded,
                    repeat: true),
                _key(IrKey.channelDown, 'Channel down',
                    Icons.expand_more_rounded,
                    repeat: true),
                _key(IrKey.channelUp, 'Channel up', Icons.expand_less_rounded,
                    repeat: true),
              ]),
              const Row(children: [
                Expanded(child: Center(child: Text('Volume'))),
                Expanded(child: Center(child: Text('Channel'))),
              ]),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              for (final start in [1, 4, 7])
                _row([for (var i = start; i < start + 3; i++) _digit(i)]),
              _row([
                const SizedBox.shrink(),
                _digit(0),
                const SizedBox.shrink()
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(List<Widget> buttons) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          for (final (index, button) in buttons.indexed) ...[
            if (index != 0) const SizedBox(width: 10),
            Expanded(child: button),
          ],
        ]),
      );

  Widget _digit(int number) {
    final key = IrKey.values.byName('digit$number');
    return TactileButton(
      key: Key('ir_digit$number'),
      semanticLabel: '$number',
      onPressed: () => _send(key),
      child: Text('$number', style: const TextStyle(fontSize: 20)),
    );
  }

  Widget _key(IrKey key, String label, IconData icon,
      {Color? color, bool repeat = false}) {
    return TactileButton(
      key: Key('ir_${key.name}'),
      semanticLabel: label,
      tooltip: label,
      height: 52,
      onPressed: () => _send(key),
      onRepeat: repeat ? () => _send(key) : null,
      child: Icon(icon, color: color),
    );
  }
}
