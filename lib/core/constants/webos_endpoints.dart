import 'package:pulse_remote/core/models/tv_models.dart';

/// LG webOS Second Screen (SSAP) endpoint URIs.
abstract final class WebOsEndpoints {
  // Audio
  static const String audioGetVolume = 'ssap://audio/getVolume';
  static const String audioSetVolume = 'ssap://audio/setVolume';
  static const String audioVolumeUp = 'ssap://audio/volumeUp';
  static const String audioVolumeDown = 'ssap://audio/volumeDown';
  static const String audioGetMute = 'ssap://audio/getMute';
  static const String audioSetMute = 'ssap://audio/setMute';
  static const String audioGetSoundOutput =
      'ssap://com.webos.service.apiadapter/audio/getSoundOutput';
  static const String audioChangeSoundOutput =
      'ssap://com.webos.service.apiadapter/audio/changeSoundOutput';

  // TV, channels & inputs
  static const String tvChannelUp = 'ssap://tv/channelUp';
  static const String tvChannelDown = 'ssap://tv/channelDown';
  static const String tvGetChannelList = 'ssap://tv/getChannelList';
  static const String tvGetCurrentChannel = 'ssap://tv/getCurrentChannel';
  static const String tvOpenChannel = 'ssap://tv/openChannel';
  static const String tvGetExternalInputList =
      'ssap://tv/getExternalInputList';
  static const String tvSwitchInput = 'ssap://tv/switchInput';

  // Media playback
  static const String mediaPlay = 'ssap://media.controls/play';
  static const String mediaPause = 'ssap://media.controls/pause';
  static const String mediaStop = 'ssap://media.controls/stop';
  static const String mediaRewind = 'ssap://media.controls/rewind';
  static const String mediaFastForward = 'ssap://media.controls/fastForward';

  // Text input (IME)
  static const String imeInsertText = 'ssap://com.webos.service.ime/insertText';
  static const String imeSendEnterKey =
      'ssap://com.webos.service.ime/sendEnterKey';
  static const String imeDeleteCharacters =
      'ssap://com.webos.service.ime/deleteCharacters';
  static const String imeRegisterRemoteKeyboard =
      'ssap://com.webos.service.ime/registerRemoteKeyboard';

  // Launcher & application manager
  static const String appListLaunchPoints =
      'ssap://com.webos.applicationManager/listLaunchPoints';
  static const String appGetForegroundAppInfo =
      'ssap://com.webos.applicationManager/getForegroundAppInfo';
  static const String appLaunch = 'ssap://system.launcher/launch';
  static const String appClose = 'ssap://system.launcher/close';
  static const String appGetAppState = 'ssap://system.launcher/getAppState';
  static const String appOpen = 'ssap://system.launcher/open';

  // System & power
  static const String systemTurnOff = 'ssap://system/turnOff';
  static const String systemGetSystemInfo = 'ssap://system/getSystemInfo';
  static const String settingsGetSystemSettings =
      'ssap://settings/getSystemSettings';

  // TV power / Screen-off (with legacy webOS fallbacks)
  static const String tvPowerTurnOffScreen =
      'ssap://com.webos.service.tvpower/power/turnOffScreen';
  static const String tvPowerTurnOnScreen =
      'ssap://com.webos.service.tvpower/power/turnOnScreen';
  static const String tvPowerTurnOffScreenLegacy =
      'ssap://com.webos.service.tv.power/turnOffScreen';
  static const String tvPowerTurnOnScreenLegacy =
      'ssap://com.webos.service.tv.power/turnOnScreen';
  static const String tvPowerGetPowerState =
      'ssap://com.webos.service.tvpower/power/getPowerState';

  // Network input (pointer & button socket)
  static const String networkInputGetPointerSocket =
      'ssap://com.webos.service.networkinput/getPointerInputSocket';

  // Notifications
  static const String notificationsCreateToast =
      'ssap://system.notifications/createToast';
  static const String notificationsCreateAlert =
      'ssap://system.notifications/createAlert';

  static String? soundOutputToWebOs(SoundOutput output) {
    switch (output) {
      case SoundOutput.tvSpeaker:
        return 'tv_speaker';
      case SoundOutput.optical:
        return 'external_optical';
      case SoundOutput.externalArc:
        return 'external_arc';
      case SoundOutput.btSoundbar:
        return 'bt_soundbar';
      case SoundOutput.headphone:
        return 'headphone';
      case SoundOutput.lineOut:
        return 'lineout';
      case SoundOutput.unknown:
        return null;
    }
  }

  static SoundOutput soundOutputFromWebOs(String? raw) {
    if (raw == null) {
      return SoundOutput.unknown;
    }
    switch (raw.trim().toLowerCase()) {
      case 'tv_speaker':
      case 'tv_external_speaker':
      case 'tv_speaker_headphone':
        return SoundOutput.tvSpeaker;
      case 'external_optical':
      case 'optical':
        return SoundOutput.optical;
      case 'external_arc':
      case 'arc':
      case 'hdmi_arc':
        return SoundOutput.externalArc;
      case 'bt_soundbar':
      case 'soundbar':
      case 'bluetooth':
        return SoundOutput.btSoundbar;
      case 'headphone':
        return SoundOutput.headphone;
      case 'lineout':
      case 'line_out':
        return SoundOutput.lineOut;
      default:
        return SoundOutput.unknown;
    }
  }
}
