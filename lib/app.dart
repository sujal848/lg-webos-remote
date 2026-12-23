import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/screens/apps_inputs_screen.dart';
import 'package:pulse_remote/ui/screens/extras_screen.dart';
import 'package:pulse_remote/ui/screens/onboarding_screen.dart';
import 'package:pulse_remote/ui/screens/remote_screen.dart';
import 'package:pulse_remote/ui/screens/settings_devices_screen.dart';
import 'package:pulse_remote/ui/screens/touchpad_screen.dart';
import 'package:pulse_remote/ui/sheets/pin_lock_overlay.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

/// Root application widget hosting provider state, theme, feedback snackbars,
/// PIN/onboarding gating, and the 4-tab OLED navigation shell.
class PulseRemoteApp extends StatefulWidget {
  const PulseRemoteApp({
    super.key,
    required this.controller,
    this.ownsController = false,
  });

  final RemoteController controller;
  final bool ownsController;

  @override
  State<PulseRemoteApp> createState() => _PulseRemoteAppState();
}

class _PulseRemoteAppState extends State<PulseRemoteApp> {
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late int _lastFeedbackSeq;

  @override
  void initState() {
    super.initState();
    _lastFeedbackSeq = widget.controller.feedbackSeq;
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant PulseRemoteApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _lastFeedbackSeq = widget.controller.feedbackSeq;
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    if (widget.ownsController) {
      widget.controller.dispose();
    }
    super.dispose();
  }

  void _onControllerChanged() {
    final RemoteController controller = widget.controller;
    if (controller.feedbackSeq == _lastFeedbackSeq) {
      return;
    }
    _lastFeedbackSeq = controller.feedbackSeq;
    final String? message = controller.feedbackBanner;
    if (message == null || message.trim().isEmpty) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final ScaffoldMessengerState? messenger = _messengerKey.currentState;
      if (messenger == null) {
        return;
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(message),
            duration: const Duration(milliseconds: 2400),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          ),
        );
      controller.clearFeedback();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<RemoteController>.value(
      value: widget.controller,
      child: Consumer<RemoteController>(
        builder: (BuildContext context, RemoteController controller, _) {
          return MaterialApp(
            title: 'PulseRemote',
            debugShowCheckedModeBanner: false,
            scaffoldMessengerKey: _messengerKey,
            theme: buildPulseTheme(controller.settings.accentPreset),
            themeMode: ThemeMode.dark,
            routes: <String, WidgetBuilder>{
              '/settings': (_) => const SettingsDevicesScreen(),
            },
            home: _buildRootGate(controller),
          );
        },
      ),
    );
  }

  Widget _buildRootGate(RemoteController controller) {
    if (!controller.initialized) {
      return const _SplashScreen();
    }
    if (controller.isLocked) {
      return const PinLockOverlay();
    }
    if (controller.needsOnboarding) {
      return const OnboardingScreen();
    }
    return const _MainShell();
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    final Color accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.keyGradient,
                border: Border.all(
                  color: accent.withOpacity(0.6),
                  width: 1.4,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: accent.withOpacity(0.28),
                    blurRadius: 28,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Icon(
                Icons.settings_remote_rounded,
                size: 32,
                color: accent,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'PulseRemote',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    letterSpacing: -0.5,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Direct Wi-Fi Control for LG webOS',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 26),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MainShell extends StatefulWidget {
  const _MainShell();

  @override
  State<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<_MainShell> {
  int _currentIndex = 0;

  static const List<_NavTabSpec> _tabs = <_NavTabSpec>[
    _NavTabSpec(
      label: 'Remote',
      icon: Icons.settings_remote_outlined,
      activeIcon: Icons.settings_remote_rounded,
    ),
    _NavTabSpec(
      label: 'Touchpad',
      icon: Icons.touch_app_outlined,
      activeIcon: Icons.touch_app_rounded,
    ),
    _NavTabSpec(
      label: 'Apps',
      icon: Icons.apps_outlined,
      activeIcon: Icons.apps_rounded,
    ),
    _NavTabSpec(
      label: 'Extras',
      icon: Icons.auto_awesome_outlined,
      activeIcon: Icons.auto_awesome_rounded,
    ),
  ];

  late final List<Widget> _pages = <Widget>[
    const RemoteScreen(),
    const TouchpadScreen(),
    const AppsInputsScreen(),
    const ExtrasScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final Color accent = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.navBarBackground,
          border: Border(
            top: BorderSide(color: AppColors.subtleBorder, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 66,
            child: Row(
              children: <Widget>[
                for (int i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: _NavBarItem(
                      spec: _tabs[i],
                      selected: i == _currentIndex,
                      accent: accent,
                      onTap: () {
                        if (_currentIndex != i) {
                          setState(() => _currentIndex = i);
                        }
                      },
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

class _NavTabSpec {
  const _NavTabSpec({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class _NavBarItem extends StatelessWidget {
  const _NavBarItem({
    required this.spec,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final _NavTabSpec spec;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fg = selected ? accent : AppColors.textMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: '${spec.label} tab',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                decoration: BoxDecoration(
                  color: selected
                      ? accent.withOpacity(0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: selected
                        ? accent.withOpacity(0.35)
                        : Colors.transparent,
                    width: 0.9,
                  ),
                ),
                child: Icon(
                  selected ? spec.activeIcon : spec.icon,
                  size: 21,
                  color: fg,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                spec.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: 0.2,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
