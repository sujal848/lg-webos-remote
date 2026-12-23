import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/core/models/tv_models.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

enum _HubSection { apps, inputs, channels, audioOut }

const List<Color> _monogramPalette = <Color>[
  Color(0xFFE50914),
  Color(0xFF00A8E1),
  Color(0xFF1DB954),
  Color(0xFF8B5CF6),
  Color(0xFFF59E0B),
  Color(0xFF0EA5E9),
  Color(0xFFEC4899),
  Color(0xFF14B8A6),
];

Color _deterministicAppColor(TvAppInfo app) {
  final lower = '${app.id} ${app.title}'.toLowerCase();
  if (lower.contains('netflix')) return const Color(0xFFE50914);
  if (lower.contains('youtube')) return const Color(0xFFFF3B30);
  if (lower.contains('prime') || lower.contains('amazon')) {
    return const Color(0xFF00A8E1);
  }
  if (lower.contains('disney') || lower.contains('hotstar')) {
    return const Color(0xFF3B82F6);
  }
  if (lower.contains('spotify')) return const Color(0xFF1DB954);

  var hash = 0;
  for (final codeUnit in app.id.codeUnits) {
    hash = (hash * 31 + codeUnit) & 0x7fffffff;
  }
  return _monogramPalette[hash % _monogramPalette.length];
}

String _monogramFor(String title) {
  final words = title
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    return words.first.substring(0, words.first.length >= 2 ? 2 : 1).toUpperCase();
  }
  return (words[0][0] + words[1][0]).toUpperCase();
}

/// Hub screen providing segmented access to Apps, Inputs, Channels, and Audio Out.
class AppsInputsScreen extends StatefulWidget {
  const AppsInputsScreen({super.key});

  @override
  State<AppsInputsScreen> createState() => _AppsInputsScreenState();
}

class _AppsInputsScreenState extends State<AppsInputsScreen> {
  final TextEditingController _searchController = TextEditingController();
  _HubSection _section = _HubSection.apps;
  String _query = '';
  bool _refreshing = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh(RemoteController controller) async {
    if (_refreshing) {
      return;
    }
    setState(() => _refreshing = true);
    try {
      await controller.refreshCatalog();
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  void _setSection(_HubSection next) {
    if (_section == next) {
      return;
    }
    setState(() {
      _section = next;
      _query = '';
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RemoteController>();
    final accent = accentColorFor(controller.settings.accentPreset);
    final showSearch =
        _section == _HubSection.apps || _section == _HubSection.channels;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Media Hub',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          controller.activeDevice?.name ??
                              (controller.isDemoMode
                                  ? 'Demo LG OLED TV'
                                  : 'No TV selected'),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (controller.isDemoMode)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.warning.withOpacity(0.5),
                        ),
                      ),
                      child: const Text(
                        'DEMO',
                        style: TextStyle(
                          color: AppColors.warning,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  Semantics(
                    button: true,
                    label: 'Refresh TV catalog',
                    child: IconButton(
                      onPressed:
                          _refreshing ? null : () => _handleRefresh(controller),
                      icon: _refreshing
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: accent,
                              ),
                            )
                          : const Icon(
                              Icons.refresh_rounded,
                              color: AppColors.textPrimary,
                            ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: _SegmentedBar(
                selected: _section,
                accent: accent,
                onChanged: _setSection,
              ),
            ),
            if (showSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: TextField(
                  key: const Key('hub_search_input'),
                  controller: _searchController,
                  style: const TextStyle(color: AppColors.textPrimary),
                  cursorColor: accent,
                  decoration: InputDecoration(
                    hintText: _section == _HubSection.apps
                        ? 'Search apps…'
                        : 'Search channels by name or number…',
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.textSecondary,
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AppColors.textSecondary,
                            ),
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onChanged: (value) => setState(() => _query = value.trim()),
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                color: accent,
                backgroundColor: AppColors.elevated,
                onRefresh: () => _handleRefresh(controller),
                child: _buildActiveSection(controller, accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveSection(RemoteController controller, Color accent) {
    switch (_section) {
      case _HubSection.apps:
        return _buildAppsView(controller, accent);
      case _HubSection.inputs:
        return _buildInputsView(controller, accent);
      case _HubSection.channels:
        return _buildChannelsView(controller, accent);
      case _HubSection.audioOut:
        return _buildAudioOutView(controller, accent);
    }
  }

  Widget _buildAppsView(RemoteController controller, Color accent) {
    final lowerQuery = _query.toLowerCase();
    final favoriteApps = controller.favoriteApps;
    final otherApps = controller.otherApps;
    final allApps = controller.tvState.apps;
    final favoriteIds = controller.settings.favoriteAppIds.toSet();
    final foregroundAppId = controller.tvState.foregroundAppId;

    if (allApps.isEmpty) {
      return _buildEmptyState(
        icon: Icons.apps_rounded,
        title: controller.isConnected ? 'No apps reported' : 'Connect to see apps',
        subtitle: controller.isConnected
            ? 'Pull down to refresh your LG TV app list.'
            : 'Apps will appear once connected to your TV or Demo Mode.',
        accent: accent,
        onAction: () => _handleRefresh(controller),
        actionLabel: 'Refresh Apps',
      );
    }

    if (lowerQuery.isNotEmpty) {
      final matches = allApps
          .where((a) =>
              a.title.toLowerCase().contains(lowerQuery) ||
              a.id.toLowerCase().contains(lowerQuery))
          .toList();
      if (matches.isEmpty) {
        return _buildEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matching apps',
          subtitle: 'No apps matched "$_query".',
          accent: accent,
        );
      }
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            sliver: _buildAppsSliverGrid(
              apps: matches,
              favoriteIds: favoriteIds,
              foregroundAppId: foregroundAppId,
              accent: accent,
              controller: controller,
            ),
          ),
        ],
      );
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (favoriteApps.isNotEmpty) ...[
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: Row(
                children: [
                  Icon(Icons.star_rounded, color: AppColors.warning, size: 16),
                  SizedBox(width: 6),
                  Text(
                    'PINNED FAVORITES',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 114,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: favoriteApps.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final app = favoriteApps[index];
                  return SizedBox(
                    width: 108,
                    child: _AppTile(
                      app: app,
                      isFavorite: true,
                      isActive: app.id == foregroundAppId,
                      accent: accent,
                      compact: true,
                      onLaunch: () => controller.launchApp(app.id),
                      onToggleFavorite: () =>
                          controller.toggleFavoriteApp(app.id),
                    ),
                  );
                },
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 18)),
        ],
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Text(
              favoriteApps.isNotEmpty ? 'ALL APPS' : 'INSTALLED APPS',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ),
        if (otherApps.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'All installed apps are pinned above.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: _buildAppsSliverGrid(
              apps: otherApps,
              favoriteIds: favoriteIds,
              foregroundAppId: foregroundAppId,
              accent: accent,
              controller: controller,
            ),
          ),
      ],
    );
  }

  SliverGrid _buildAppsSliverGrid({
    required List<TvAppInfo> apps,
    required Set<String> favoriteIds,
    required String? foregroundAppId,
    required Color accent,
    required RemoteController controller,
  }) {
    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.9,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final app = apps[index];
          return _AppTile(
            app: app,
            isFavorite: favoriteIds.contains(app.id),
            isActive: app.id == foregroundAppId,
            accent: accent,
            onLaunch: () => controller.launchApp(app.id),
            onToggleFavorite: () => controller.toggleFavoriteApp(app.id),
          );
        },
        childCount: apps.length,
      ),
    );
  }

  Widget _buildInputsView(RemoteController controller, Color accent) {
    final inputs = controller.tvState.inputs;
    final foregroundAppId = controller.tvState.foregroundAppId;

    if (inputs.isEmpty) {
      return _buildEmptyState(
        icon: Icons.settings_input_hdmi_rounded,
        title: 'No inputs available',
        subtitle: 'Pull down to refresh HDMI and AV inputs from your TV.',
        accent: accent,
        onAction: () => _handleRefresh(controller),
        actionLabel: 'Refresh Inputs',
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: inputs.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final input = inputs[index];
        final isActive =
            input.appId != null && input.appId == foregroundAppId;

        return Semantics(
          button: true,
          selected: isActive,
          label:
              'Switch to ${input.label}, ${input.connected ? 'connected' : 'no signal'}',
          child: InkWell(
            onTap: () => controller.switchInput(input.id),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              constraints: const BoxConstraints(minHeight: 72),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: isActive ? accent.withOpacity(0.14) : AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isActive ? accent : AppColors.border,
                  width: isActive ? 1.4 : 1,
                ),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: accent.withOpacity(0.18),
                          blurRadius: 16,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppColors.elevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isActive ? accent : AppColors.border,
                      ),
                    ),
                    child: Icon(
                      input.id.toUpperCase().contains('HDMI')
                          ? Icons.settings_input_hdmi_rounded
                          : Icons.input_rounded,
                      color: isActive ? accent : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          input.label,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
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
                            const SizedBox(width: 6),
                            Text(
                              input.connected ? 'Signal connected' : 'Idle',
                              style: TextStyle(
                                color: input.connected
                                    ? AppColors.success
                                    : AppColors.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (isActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'ACTIVE',
                        style: TextStyle(
                          color: accent,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                        ),
                      ),
                    )
                  else
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildChannelsView(RemoteController controller, Color accent) {
    final channels = controller.tvState.channels;
    final lowerQuery = _query.toLowerCase();
    final filtered = lowerQuery.isEmpty
        ? channels
        : channels
            .where(
              (c) =>
                  c.name.toLowerCase().contains(lowerQuery) ||
                  c.number.toLowerCase().contains(lowerQuery),
            )
            .toList();

    if (channels.isEmpty) {
      return _buildEmptyState(
        icon: Icons.live_tv_rounded,
        title: 'No channels loaded',
        subtitle: 'Pull down to fetch Live TV channels from your LG TV.',
        accent: accent,
        onAction: () => _handleRefresh(controller),
        actionLabel: 'Refresh Channels',
      );
    }

    if (filtered.isEmpty) {
      return _buildEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No matching channels',
        subtitle: 'No channels matched "$_query".',
        accent: accent,
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final channel = filtered[index];
        final isActive =
            controller.tvState.currentChannelNumber == channel.number &&
                channel.number.isNotEmpty;

        return Semantics(
          button: true,
          selected: isActive,
          label: 'Channel ${channel.number}, ${channel.name}',
          child: InkWell(
            onTap: () => controller.openChannel(channel.id),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isActive ? accent.withOpacity(0.14) : AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isActive ? accent : AppColors.border,
                  width: isActive ? 1.3 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 52),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? accent.withOpacity(0.22)
                          : AppColors.elevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isActive ? accent : AppColors.border,
                      ),
                    ),
                    child: Text(
                      channel.number,
                      textAlign: TextAlign.center,
                      style: AppColors.tabular(
                        TextStyle(
                          color: isActive ? accent : AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          channel.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (channel.type != null && channel.type!.isNotEmpty)
                          Text(
                            channel.type!,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    isActive
                        ? Icons.graphic_eq_rounded
                        : Icons.play_arrow_rounded,
                    color: isActive ? accent : AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAudioOutView(RemoteController controller, Color accent) {
    final current = controller.tvState.soundOutput;
    final options = <_AudioOption>[
      const _AudioOption(
        output: SoundOutput.tvSpeaker,
        label: 'TV Speaker',
        subtitle: 'Built-in television speakers',
        icon: Icons.tv_rounded,
      ),
      const _AudioOption(
        output: SoundOutput.optical,
        label: 'Optical',
        subtitle: 'Digital Optical / TOSLINK soundbar',
        icon: Icons.settings_input_component_rounded,
      ),
      const _AudioOption(
        output: SoundOutput.externalArc,
        label: 'HDMI ARC',
        subtitle: 'Audio Return Channel / eARC receiver',
        icon: Icons.surround_sound_rounded,
      ),
      const _AudioOption(
        output: SoundOutput.btSoundbar,
        label: 'Bluetooth',
        subtitle: 'Wireless Bluetooth speaker or soundbar',
        icon: Icons.bluetooth_audio_rounded,
      ),
      const _AudioOption(
        output: SoundOutput.headphone,
        label: 'Headphone',
        subtitle: 'Wired headphones output',
        icon: Icons.headphones_rounded,
      ),
      const _AudioOption(
        output: SoundOutput.lineOut,
        label: 'Line Out',
        subtitle: 'Analog audio line output',
        icon: Icons.speaker_rounded,
      ),
    ];

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: options.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final option = options[index];
        final selected = current == option.output;

        return Semantics(
          button: true,
          selected: selected,
          label: 'Audio output ${option.label}',
          child: InkWell(
            onTap: () => controller.setSoundOutput(option.output),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              constraints: const BoxConstraints(minHeight: 68),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: selected ? accent.withOpacity(0.14) : AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? accent : AppColors.border,
                  width: selected ? 1.4 : 1,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: accent.withOpacity(0.18),
                          blurRadius: 16,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: selected
                          ? accent.withOpacity(0.2)
                          : AppColors.elevated,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      option.icon,
                      color: selected ? accent : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          option.label,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          option.subtitle,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: selected ? accent : AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color accent,
    VoidCallback? onAction,
    String? actionLabel,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 48),
        Icon(icon, size: 46, color: AppColors.textMuted),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        if (onAction != null && actionLabel != null) ...[
          const SizedBox(height: 20),
          Center(
            child: OutlinedButton.icon(
              onPressed: onAction,
              icon: Icon(Icons.refresh_rounded, color: accent),
              label: Text(actionLabel, style: TextStyle(color: accent)),
            ),
          ),
        ],
      ],
    );
  }
}

class _SegmentedBar extends StatelessWidget {
  const _SegmentedBar({
    required this.selected,
    required this.accent,
    required this.onChanged,
  });

  final _HubSection selected;
  final Color accent;
  final ValueChanged<_HubSection> onChanged;

  @override
  Widget build(BuildContext context) {
    const items = <(_HubSection, String)>[
      (_HubSection.apps, 'Apps'),
      (_HubSection.inputs, 'Inputs'),
      (_HubSection.channels, 'Channels'),
      (_HubSection.audioOut, 'Audio Out'),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: items.map((entry) {
          final isSelected = selected == entry.$1;
          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: '${entry.$2} tab',
              child: InkWell(
                key: Key('hub_segment_${entry.$1.name}'),
                onTap: () => onChanged(entry.$1),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  constraints: const BoxConstraints(minHeight: 40),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? accent.withOpacity(0.18)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? accent.withOpacity(0.65)
                          : Colors.transparent,
                    ),
                  ),
                  child: Text(
                    entry.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isSelected ? accent : AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _AppTile extends StatelessWidget {
  const _AppTile({
    required this.app,
    required this.isFavorite,
    required this.isActive,
    required this.accent,
    required this.onLaunch,
    required this.onToggleFavorite,
    this.compact = false,
  });

  final TvAppInfo app;
  final bool isFavorite;
  final bool isActive;
  final Color accent;
  final VoidCallback onLaunch;
  final VoidCallback onToggleFavorite;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final badgeColor = _deterministicAppColor(app);
    return Semantics(
      button: true,
      label: 'Launch ${app.title}',
      child: Material(
        color: isActive ? accent.withOpacity(0.12) : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onLaunch,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isActive ? accent : AppColors.border,
                width: isActive ? 1.4 : 1,
              ),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: accent.withOpacity(0.2),
                        blurRadius: 14,
                      ),
                    ]
                  : null,
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -6,
                  right: -6,
                  child: Semantics(
                    button: true,
                    label: isFavorite
                        ? 'Unpin ${app.title} from favorites'
                        : 'Pin ${app.title} to favorites',
                    child: IconButton(
                      constraints:
                          const BoxConstraints(minWidth: 36, minHeight: 36),
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      onPressed: onToggleFavorite,
                      icon: Icon(
                        isFavorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: isFavorite
                            ? AppColors.warning
                            : AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 8),
                      _AppIconBadge(
                        app: app,
                        color: badgeColor,
                        size: compact ? 42 : 48,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        app.title,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: compact ? 11 : 12,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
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

class _AppIconBadge extends StatelessWidget {
  const _AppIconBadge({
    required this.app,
    required this.color,
    required this.size,
  });

  final TvAppInfo app;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withOpacity(0.95),
            color.withOpacity(0.62),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.16)),
      ),
      child: Text(
        _monogramFor(app.title),
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );

    final url = app.iconUrl;
    if (url == null || url.isEmpty) {
      return fallback;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}

class _AudioOption {
  const _AudioOption({
    required this.output,
    required this.label,
    required this.subtitle,
    required this.icon,
  });

  final SoundOutput output;
  final String label;
  final String subtitle;
  final IconData icon;
}
