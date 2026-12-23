import 'package:pulse_remote/core/models/tv_models.dart';

/// Starter macros seeded on first launch when no custom macros exist yet.
List<RemoteMacro> buildDefaultMacros() {
  return const <RemoteMacro>[
    RemoteMacro(
      id: 'macro_movie_night',
      name: 'Movie Night',
      iconName: 'movie',
      steps: <MacroStep>[
        MacroStep(type: MacroStepType.launchApp, value: 'netflix'),
        MacroStep(type: MacroStepType.delayMs, value: '450'),
        MacroStep(type: MacroStepType.setMute, value: 'false'),
        MacroStep(type: MacroStepType.setVolume, value: '24'),
        MacroStep(type: MacroStepType.toast, value: 'Movie Night ready'),
      ],
    ),
    RemoteMacro(
      id: 'macro_audio_only_youtube',
      name: 'Audio Only YouTube',
      iconName: 'music',
      steps: <MacroStep>[
        MacroStep(
          type: MacroStepType.launchApp,
          value: 'youtube.leanback.v4',
        ),
        MacroStep(type: MacroStepType.delayMs, value: '500'),
        MacroStep(type: MacroStepType.setMute, value: 'false'),
        MacroStep(type: MacroStepType.setVolume, value: '18'),
        MacroStep(type: MacroStepType.screenOff, value: 'true'),
      ],
    ),
    RemoteMacro(
      id: 'macro_quiet_night',
      name: 'Quiet Night',
      iconName: 'moon',
      steps: <MacroStep>[
        MacroStep(type: MacroStepType.setMute, value: 'false'),
        MacroStep(type: MacroStepType.setVolume, value: '8'),
        MacroStep(type: MacroStepType.toast, value: 'Quiet Night volume: 8'),
      ],
    ),
    RemoteMacro(
      id: 'macro_live_tv',
      name: 'Live TV',
      iconName: 'tv',
      steps: <MacroStep>[
        MacroStep(type: MacroStepType.screenOff, value: 'false'),
        MacroStep(type: MacroStepType.launchApp, value: 'com.webos.app.livetv'),
        MacroStep(type: MacroStepType.delayMs, value: '300'),
        MacroStep(type: MacroStepType.setMute, value: 'false'),
      ],
    ),
  ];
}
