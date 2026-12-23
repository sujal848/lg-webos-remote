import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/screens/infrared_screen.dart';
import 'package:pulse_remote/ui/sheets/keyboard_sheet.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';
import 'package:pulse_remote/ui/widgets/dpad_widget.dart';
import 'package:pulse_remote/ui/widgets/numpad_sheet.dart';
import 'package:pulse_remote/ui/widgets/remote_top_bar.dart';
import 'package:pulse_remote/ui/widgets/tactile_button.dart';

/// Primary OLED hardware remote control screen for LG webOS TVs.
class RemoteScreen extends StatefulWidget {
  const RemoteScreen({super.key});

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  double? _dragVolume;
  int? _lastSliderSent;

  @override
  Widget build(BuildContext context) {
    final RemoteController controller = context.watch<RemoteController>();
    final TvState state = controller.tvState;
    final Color accent = Theme.of(context).colorScheme.primary;
    final double displayVolume =
        (_dragVolume ?? controller.volume.toDouble()).clamp(0.0, 100.0);
    final bool isOfflineOrSleeping =
        state.status == ConnectionStatus.disconnected ||
            state.status == ConnectionStatus.sleeping ||
            state.status == ConnectionStatus.error;

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const RemoteTopBar(),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Status banner for offline, sleeping, error, or pairing states.
                  if (isOfflineOrSleeping) ...<Widget>[
                    _OfflineBannerCard(
                      state: state,
                      onWake: () => controller.wakeTv(),
                      onReconnect: () => controller.reconnect(),
                    ),
                    const SizedBox(height: 6),
                    const InfraredButton(),
                    const SizedBox(height: 14),
                  ] else if (state.status ==
                      ConnectionStatus.awaitingPairing) ...<Widget>[
                    _InlineStatusStrip(
                      color: AppColors.warning,
                      icon: Icons.tv_rounded,
                      message:
                          state.statusMessage ?? 'Accept pairing prompt on TV',
                      showProgress: true,
                    ),
                    const SizedBox(height: 14),
                  ] else if (state.status == ConnectionStatus.connecting ||
                      state.status == ConnectionStatus.discovering) ...<Widget>[
                    _InlineStatusStrip(
                      color: accent,
                      icon: Icons.wifi_tethering_rounded,
                      message: state.statusMessage ?? 'Connecting to LG TV…',
                      showProgress: true,
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Hero row: Power / Wake, Screen Off (Audio Only), Input, Mute.
                  _buildHeroRow(controller, state, accent),
                  const SizedBox(height: 18),

                  // Sculpted circular D-pad.
                  Center(
                    child: LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints c) {
                        final double dialSize =
                            (c.maxWidth * 0.66).clamp(204.0, 238.0);
                        return DpadWidget(
                          size: dialSize,
                          onDirection: controller.pressButton,
                          onOk: () => controller.pressButton(TvButton.enter),
                          onOkLongPress: () =>
                              controller.pressButton(TvButton.menu),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Navigation utility row: Back, Home, Q.Menu, Exit.
                  _buildNavUtilityRow(controller, accent),
                  const SizedBox(height: 16),

                  // Rocker deck: Volume | Info/Guide/123/List | Channel.
                  _buildRockerDeck(controller, state, accent),
                  const SizedBox(height: 14),

                  // Live volume slider card.
                  _buildVolumeSliderCard(
                    controller: controller,
                    displayVolume: displayVolume,
                    isMuted: controller.isMuted,
                    accent: accent,
                  ),
                  const SizedBox(height: 12),

                  // Compact media transport bar.
                  _buildMediaTransportBar(controller, accent),
                  const SizedBox(height: 12),

                  // LG color dot keys + quick Keyboard pill.
                  _buildColorAndKeyboardRow(context, controller, accent),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroRow(
    RemoteController controller,
    TvState state,
    Color accent,
  ) {
    final bool isPoweredOn = state.poweredOn &&
        state.status != ConnectionStatus.sleeping &&
        state.status != ConnectionStatus.disconnected &&
        state.status != ConnectionStatus.error;
    final bool isScreenOff = state.screenOff;
    final bool isMuted = controller.isMuted;

    return Row(
      children: <Widget>[
        Expanded(
          child: _LabeledRemoteKey(
            key: const Key('btn_power'),
            semanticLabel: isPoweredOn ? 'Turn TV off' : 'Wake TV',
            icon: isPoweredOn
                ? Icons.power_settings_new_rounded
                : Icons.wb_sunny_outlined,
            label: isPoweredOn ? 'POWER' : 'WAKE',
            iconColor: isPoweredOn ? AppColors.danger : AppColors.success,
            activeColor: isPoweredOn ? AppColors.danger : AppColors.success,
            borderColor: (isPoweredOn ? AppColors.danger : AppColors.success)
                .withOpacity(0.45),
            isActive: !isPoweredOn,
            onPressed: () {
              if (isPoweredOn) {
                controller.powerToggle();
              } else {
                controller.wakeTv();
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _LabeledRemoteKey(
            key: const Key('btn_screen_off'),
            semanticLabel: isScreenOff
                ? 'Turn TV screen back on'
                : 'Screen off audio only mode',
            icon: isScreenOff
                ? Icons.bedtime_rounded
                : Icons.bedtime_outlined,
            label: 'AUDIO',
            iconColor: isScreenOff ? accent : AppColors.textPrimary,
            activeColor: accent,
            isActive: isScreenOff,
            onPressed: () => controller.toggleScreenOff(),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _LabeledRemoteKey(
            key: const Key('btn_input'),
            semanticLabel: 'Switch TV input source',
            icon: Icons.input_rounded,
            label: 'INPUT',
            iconColor: AppColors.textPrimary,
            activeColor: accent,
            onPressed: () => _showInputsSheet(context, controller),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _LabeledRemoteKey(
            key: const Key('btn_mute'),
            semanticLabel: isMuted ? 'Unmute TV' : 'Mute TV',
            icon: isMuted
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            label: isMuted ? 'MUTED' : 'MUTE',
            iconColor: isMuted ? AppColors.danger : AppColors.textPrimary,
            activeColor: AppColors.danger,
            isActive: isMuted,
            onPressed: () => controller.toggleMute(),
          ),
        ),
      ],
    );
  }

  Widget _buildNavUtilityRow(RemoteController controller, Color accent) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _CompactPillKey(
            key: const Key('btn_back'),
            semanticLabel: 'Back',
            icon: Icons.arrow_back_rounded,
            label: 'BACK',
            onPressed: () => controller.pressButton(TvButton.back),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _CompactPillKey(
            key: const Key('btn_home'),
            semanticLabel: 'Home',
            icon: Icons.home_rounded,
            label: 'HOME',
            iconColor: accent,
            borderColor: accent.withOpacity(0.35),
            onPressed: () => controller.pressButton(TvButton.home),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _CompactPillKey(
            key: const Key('btn_qmenu'),
            semanticLabel: 'Quick settings menu',
            icon: Icons.tune_rounded,
            label: 'Q.MENU',
            onPressed: () => controller.pressButton(TvButton.qMenu),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _CompactPillKey(
            key: const Key('btn_exit'),
            semanticLabel: 'Exit menu',
            icon: Icons.close_rounded,
            label: 'EXIT',
            onPressed: () => controller.pressButton(TvButton.exit),
          ),
        ),
      ],
    );
  }

  Widget _buildRockerDeck(
    RemoteController controller,
    TvState state,
    Color accent,
  ) {
    final String channelLabel =
        (state.currentChannelNumber != null &&
                state.currentChannelNumber!.isNotEmpty)
            ? state.currentChannelNumber!
            : 'CH';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        // Vertical Volume Rocker.
        Expanded(
          flex: 10,
          child: _HardwareRocker(
            topKey: const Key('btn_vol_up'),
            bottomKey: const Key('btn_vol_down'),
            readoutKey: const Key('volume_readout'),
            topLabel: 'Volume up',
            bottomLabel: 'Volume down',
            topIcon: Icons.add_rounded,
            bottomIcon: Icons.remove_rounded,
            caption: controller.isMuted ? 'MUTED' : 'VOL',
            readout: controller.isMuted ? '—' : '${controller.volume}',
            readoutColor:
                controller.isMuted ? AppColors.danger : AppColors.textPrimary,
            accent: accent,
            onTopRepeat: () => controller.pressButton(TvButton.volumeUp),
            onBottomRepeat: () => controller.pressButton(TvButton.volumeDown),
          ),
        ),
        const SizedBox(width: 12),

        // Center utility column: Info / Guide / 123 Numpad / List.
        Expanded(
          flex: 11,
          child: SizedBox(
            height: 210,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                _CenterUtilityButton(
                  key: const Key('btn_info'),
                  semanticLabel: 'Program info',
                  icon: Icons.info_outline_rounded,
                  label: 'INFO',
                  onPressed: () => controller.pressButton(TvButton.info),
                ),
                _CenterUtilityButton(
                  key: const Key('btn_guide'),
                  semanticLabel: 'TV Guide',
                  icon: Icons.calendar_view_day_rounded,
                  label: 'GUIDE',
                  onPressed: () => controller.pressButton(TvButton.guide),
                ),
                _CenterUtilityButton(
                  key: const Key('btn_numpad'),
                  semanticLabel: 'Open number pad',
                  icon: Icons.dialpad_rounded,
                  label: '123',
                  accentColor: accent,
                  onPressed: () => showNumpadSheet(context),
                ),
                _CenterUtilityButton(
                  key: const Key('btn_list'),
                  semanticLabel: 'Channel list',
                  icon: Icons.format_list_bulleted_rounded,
                  label: 'LIST',
                  onPressed: () => controller.pressButton(TvButton.list),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Vertical Channel Rocker.
        Expanded(
          flex: 10,
          child: _HardwareRocker(
            topKey: const Key('btn_ch_up'),
            bottomKey: const Key('btn_ch_down'),
            readoutKey: const Key('channel_readout'),
            topLabel: 'Channel up',
            bottomLabel: 'Channel down',
            topIcon: Icons.keyboard_arrow_up_rounded,
            bottomIcon: Icons.keyboard_arrow_down_rounded,
            caption: 'CH',
            readout: channelLabel,
            readoutColor: AppColors.textPrimary,
            accent: accent,
            onTopRepeat: () => controller.pressButton(TvButton.channelUp),
            onBottomRepeat: () => controller.pressButton(TvButton.channelDown),
          ),
        ),
      ],
    );
  }

  Widget _buildVolumeSliderCard({
    required RemoteController controller,
    required double displayVolume,
    required bool isMuted,
    required Color accent,
  }) {
    final int rounded = displayVolume.round();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: AppColors.deckGradient,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isMuted ? Icons.volume_off_rounded : Icons.volume_down_rounded,
            size: 20,
            color: isMuted ? AppColors.danger : AppColors.textSecondary,
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: isMuted ? AppColors.danger : accent,
                thumbColor: isMuted ? AppColors.danger : AppColors.textPrimary,
                overlayColor:
                    (isMuted ? AppColors.danger : accent).withOpacity(0.18),
              ),
              child: Slider(
                key: const Key('volume_slider'),
                value: displayVolume,
                min: 0,
                max: 100,
                divisions: 100,
                semanticFormatterCallback: (double v) =>
                    'Volume ${v.round()} percent',
                onChangeStart: (double value) {
                  setState(() => _dragVolume = value);
                  _lastSliderSent = null;
                },
                onChanged: (double value) {
                  setState(() => _dragVolume = value);
                  final int next = value.round();
                  if (next != _lastSliderSent) {
                    _lastSliderSent = next;
                    controller.setVolume(next);
                  }
                },
                onChangeEnd: (double value) {
                  controller.setVolume(value.round());
                  setState(() {
                    _dragVolume = null;
                    _lastSliderSent = null;
                  });
                },
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              '$rounded',
              textAlign: TextAlign.end,
              style: AppColors.tabular(
                TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isMuted ? AppColors.danger : AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaTransportBar(RemoteController controller, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _TransportKey(
              key: const Key('btn_rewind'),
              semanticLabel: 'Rewind',
              icon: Icons.fast_rewind_rounded,
              onPressed: () => controller.pressButton(TvButton.rewind),
            ),
          ),
          Expanded(
            child: _TransportKey(
              key: const Key('btn_play'),
              semanticLabel: 'Play',
              icon: Icons.play_arrow_rounded,
              iconColor: accent,
              iconSize: 28,
              onPressed: () => controller.pressButton(TvButton.play),
            ),
          ),
          Expanded(
            child: _TransportKey(
              key: const Key('btn_pause'),
              semanticLabel: 'Pause',
              icon: Icons.pause_rounded,
              onPressed: () => controller.pressButton(TvButton.pause),
            ),
          ),
          Expanded(
            child: _TransportKey(
              key: const Key('btn_stop'),
              semanticLabel: 'Stop',
              icon: Icons.stop_rounded,
              onPressed: () => controller.pressButton(TvButton.stop),
            ),
          ),
          Expanded(
            child: _TransportKey(
              key: const Key('btn_fast_forward'),
              semanticLabel: 'Fast forward',
              icon: Icons.fast_forward_rounded,
              onPressed: () => controller.pressButton(TvButton.fastForward),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorAndKeyboardRow(
    BuildContext context,
    RemoteController controller,
    Color accent,
  ) {
    return Row(
      children: <Widget>[
        _ColorDotKey(
          key: const Key('btn_red'),
          semanticLabel: 'Red button',
          color: AppColors.lgRed,
          onPressed: () => controller.pressButton(TvButton.red),
        ),
        const SizedBox(width: 8),
        _ColorDotKey(
          key: const Key('btn_green'),
          semanticLabel: 'Green button',
          color: AppColors.lgGreen,
          onPressed: () => controller.pressButton(TvButton.green),
        ),
        const SizedBox(width: 8),
        _ColorDotKey(
          key: const Key('btn_yellow'),
          semanticLabel: 'Yellow button',
          color: AppColors.lgYellow,
          onPressed: () => controller.pressButton(TvButton.yellow),
        ),
        const SizedBox(width: 8),
        _ColorDotKey(
          key: const Key('btn_blue'),
          semanticLabel: 'Blue button',
          color: AppColors.lgBlue,
          onPressed: () => controller.pressButton(TvButton.blue),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TactileButton(
            key: const Key('btn_keyboard'),
            semanticLabel: 'Open phone keyboard for TV input',
            height: 48,
            borderRadius: BorderRadius.circular(14),
            borderColor: accent.withOpacity(0.32),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            onPressed: () => showKeyboardSheet(context),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.keyboard_alt_outlined, size: 18, color: accent),
                const SizedBox(width: 6),
                const Flexible(
                  child: Text(
                    'KEYBOARD',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showInputsSheet(
    BuildContext context,
    RemoteController controller,
  ) {
    final List<TvInput> inputs = controller.tvState.inputs;
    final Color accent = Theme.of(context).colorScheme.primary;

    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Text(
                    'SWITCH INPUT',
                    style: Theme.of(sheetContext).textTheme.labelMedium?.copyWith(
                          letterSpacing: 1.3,
                        ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      controller.pressButton(TvButton.menu);
                    },
                    icon: const Icon(Icons.menu_rounded, size: 18),
                    label: const Text('TV Menu'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (inputs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No inputs loaded yet. Connect to your TV or open TV Menu.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: inputs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, int i) {
                      final TvInput input = inputs[i];
                      return TactileButton(
                        semanticLabel: 'Switch to ${input.label}',
                        height: 54,
                        borderRadius: BorderRadius.circular(14),
                        borderColor: input.connected
                            ? accent.withOpacity(0.4)
                            : AppColors.border,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        onPressed: () {
                          controller.switchInput(input.id);
                          Navigator.of(sheetContext).pop();
                        },
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.settings_input_hdmi_rounded,
                              size: 20,
                              color: input.connected
                                  ? accent
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                input.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: input.connected
                                    ? AppColors.success
                                    : AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _OfflineBannerCard extends StatelessWidget {
  const _OfflineBannerCard({
    required this.state,
    required this.onWake,
    required this.onReconnect,
  });

  final TvState state;
  final VoidCallback onWake;
  final VoidCallback onReconnect;

  @override
  Widget build(BuildContext context) {
    final bool isError = state.status == ConnectionStatus.error;
    final bool isSleeping = state.status == ConnectionStatus.sleeping;
    final Color tint = isError ? AppColors.danger : AppColors.warning;

    final String title = isError
        ? 'Connection Lost'
        : (isSleeping ? 'TV Is Sleeping' : 'TV Is Disconnected');
    final String subtitle = state.statusMessage ??
        (isSleeping
            ? 'Send Wake-on-LAN or reconnect to resume control.'
            : 'Make sure your phone and LG TV are on the same Wi-Fi.');

    return Container(
      key: const Key('status_banner_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tint.withOpacity(0.45)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: tint.withOpacity(0.08),
            blurRadius: 18,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tint.withOpacity(0.14),
                ),
                child: Icon(
                  isError
                      ? Icons.wifi_off_rounded
                      : (isSleeping
                          ? Icons.bedtime_rounded
                          : Icons.tv_off_rounded),
                  size: 18,
                  color: tint,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: TactileButton(
                  key: const Key('btn_wake_tv'),
                  semanticLabel: 'Wake TV over Wi-Fi',
                  height: 48,
                  borderRadius: BorderRadius.circular(13),
                  isActive: true,
                  activeColor: AppColors.success,
                  onPressed: onWake,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.power_settings_new_rounded,
                        size: 18,
                        color: AppColors.success,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'WAKE TV',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TactileButton(
                  key: const Key('btn_reconnect'),
                  semanticLabel: 'Reconnect to TV',
                  height: 48,
                  borderRadius: BorderRadius.circular(13),
                  onPressed: onReconnect,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.refresh_rounded,
                        size: 18,
                        color: AppColors.textPrimary,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'RECONNECT',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: AppColors.textPrimary,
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
}

class _InlineStatusStrip extends StatelessWidget {
  const _InlineStatusStrip({
    required this.color,
    required this.icon,
    required this.message,
    this.showProgress = false,
  });

  final Color color;
  final IconData icon;
  final String message;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          if (showProgress) ...<Widget>[
            const SizedBox(width: 10),
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: color,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LabeledRemoteKey extends StatelessWidget {
  const _LabeledRemoteKey({
    super.key,
    required this.semanticLabel,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.iconColor = AppColors.textPrimary,
    this.activeColor,
    this.borderColor,
    this.isActive = false,
  });

  final String semanticLabel;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color iconColor;
  final Color? activeColor;
  final Color? borderColor;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return TactileButton(
      semanticLabel: semanticLabel,
      height: 60,
      borderRadius: BorderRadius.circular(18),
      activeColor: activeColor,
      borderColor: borderColor,
      isActive: isActive,
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 22, color: iconColor),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: isActive ? iconColor : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactPillKey extends StatelessWidget {
  const _CompactPillKey({
    super.key,
    required this.semanticLabel,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.iconColor = AppColors.textPrimary,
    this.borderColor,
  });

  final String semanticLabel;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color iconColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return TactileButton(
      semanticLabel: semanticLabel,
      height: 50,
      borderRadius: BorderRadius.circular(15),
      borderColor: borderColor,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _HardwareRocker extends StatelessWidget {
  const _HardwareRocker({
    required this.topKey,
    required this.bottomKey,
    required this.readoutKey,
    required this.topLabel,
    required this.bottomLabel,
    required this.topIcon,
    required this.bottomIcon,
    required this.caption,
    required this.readout,
    required this.readoutColor,
    required this.accent,
    required this.onTopRepeat,
    required this.onBottomRepeat,
  });

  final Key topKey;
  final Key bottomKey;
  final Key readoutKey;
  final String topLabel;
  final String bottomLabel;
  final IconData topIcon;
  final IconData bottomIcon;
  final String caption;
  final String readout;
  final Color readoutColor;
  final Color accent;
  final VoidCallback onTopRepeat;
  final VoidCallback onBottomRepeat;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 210,
      decoration: BoxDecoration(
        gradient: AppColors.keyGradient,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border, width: 1.1),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x80000000),
            offset: Offset(0, 8),
            blurRadius: 18,
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            flex: 3,
            child: TactileButton(
              key: topKey,
              semanticLabel: topLabel,
              width: double.infinity,
              minHeight: 56,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(27)),
              backgroundColor: Colors.transparent,
              borderColor: Colors.transparent,
              activeColor: accent,
              elevated: false,
              gradient: const LinearGradient(
                colors: <Color>[Colors.transparent, Colors.transparent],
              ),
              onRepeat: onTopRepeat,
              child: Icon(topIcon, size: 28, color: AppColors.textPrimary),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  caption,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  readout,
                  key: readoutKey,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppColors.tabular(
                    TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: readoutColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: TactileButton(
              key: bottomKey,
              semanticLabel: bottomLabel,
              width: double.infinity,
              minHeight: 56,
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(27)),
              backgroundColor: Colors.transparent,
              borderColor: Colors.transparent,
              activeColor: accent,
              elevated: false,
              gradient: const LinearGradient(
                colors: <Color>[Colors.transparent, Colors.transparent],
              ),
              onRepeat: onBottomRepeat,
              child: Icon(bottomIcon, size: 28, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _CenterUtilityButton extends StatelessWidget {
  const _CenterUtilityButton({
    super.key,
    required this.semanticLabel,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.accentColor,
  });

  final String semanticLabel;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final Color fg = accentColor ?? AppColors.textPrimary;

    return TactileButton(
      semanticLabel: semanticLabel,
      height: 48,
      width: double.infinity,
      borderRadius: BorderRadius.circular(14),
      borderColor: accentColor?.withOpacity(0.45),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransportKey extends StatelessWidget {
  const _TransportKey({
    super.key,
    required this.semanticLabel,
    required this.icon,
    required this.onPressed,
    this.iconColor = AppColors.textPrimary,
    this.iconSize = 23,
  });

  final String semanticLabel;
  final IconData icon;
  final VoidCallback onPressed;
  final Color iconColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return TactileButton(
      semanticLabel: semanticLabel,
      height: 48,
      minWidth: 48,
      borderRadius: BorderRadius.circular(14),
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      elevated: false,
      gradient: const LinearGradient(
        colors: <Color>[Colors.transparent, Colors.transparent],
      ),
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: Icon(icon, size: iconSize, color: iconColor),
    );
  }
}

class _ColorDotKey extends StatelessWidget {
  const _ColorDotKey({
    super.key,
    required this.semanticLabel,
    required this.color,
    required this.onPressed,
  });

  final String semanticLabel;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TactileButton(
      semanticLabel: semanticLabel,
      width: 48,
      height: 48,
      minWidth: 48,
      minHeight: 48,
      shape: BoxShape.circle,
      backgroundColor: AppColors.surface,
      borderColor: color.withOpacity(0.32),
      activeColor: color,
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: color.withOpacity(0.65),
              blurRadius: 8,
            ),
          ],
        ),
      ),
    );
  }
}
