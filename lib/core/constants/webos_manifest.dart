/// LG webOS SSAP pairing registration manifest and permission set.
abstract final class WebOsManifest {
  static const List<String> permissions = <String>[
    'LAUNCH',
    'LAUNCH_WEBAPP',
    'APP_TO_APP',
    'CLOSE',
    'TEST_OPEN',
    'TEST_PROTECTED',
    'CONTROL_AUDIO',
    'CONTROL_DISPLAY',
    'CONTROL_INPUT_JOYSTICK',
    'CONTROL_INPUT_MEDIA_RECORDING',
    'CONTROL_INPUT_MEDIA_PLAYBACK',
    'CONTROL_INPUT_TV',
    'CONTROL_INPUT_TEXT',
    'CONTROL_MOUSE_AND_KEYBOARD',
    'CONTROL_POWER',
    'CONTROL_TV_SCREEN',
    'CONTROL_TV_STANDBY',
    'CONTROL_FAVORITE_GROUP',
    'CONTROL_USER_INFO',
    'CONTROL_BLUETOOTH',
    'CONTROL_TIMER_INFO',
    'CONTROL_RECORDING',
    'READ_APP_STATUS',
    'READ_CURRENT_CHANNEL',
    'READ_INPUT_DEVICE_LIST',
    'READ_NETWORK_STATE',
    'READ_RUNNING_APPS',
    'READ_TV_CHANNEL_LIST',
    'READ_POWER_STATE',
    'READ_COUNTRY_INFO',
    'READ_SETTINGS',
    'READ_INSTALLED_APPS',
    'READ_LGE_SDX',
    'READ_LGE_TV_INPUT_EVENTS',
    'READ_TV_PROGRAM_INFO',
    'READ_UPDATE_INFO',
    'READ_STORAGE_DEVICE_LIST',
    'READ_TV_CURRENT_TIME',
    'READ_RECORDING_LIST',
    'READ_RECORDING_SCHEDULE',
    'READ_RECORDING_STATE',
    'READ_NOTIFICATION_STATE',
    'READ_NETWORK_DEVICE_LIST',
    'READ_EXTENSION_INPUT_DEVICE_LIST',
    'WRITE_NOTIFICATION_TOAST',
    'WRITE_RECORDING_LIST',
    'WRITE_RECORDING_SCHEDULE',
    'CHECK_BLUETOOTH_DEVICE',
    'STB_INTERNAL_CONNECTION',
    'UPDATE_FROM_REMOTE_APP',
  ];

  /// Returns a fresh JSON-serializable registration payload for `type: register`.
  static Map<String, dynamic> buildRegistrationPayload({String? clientKey}) {
    final payload = <String, dynamic>{
      'forcePairing': false,
      'pairingType': 'PROMPT',
      'manifest': <String, dynamic>{
        'manifestVersion': 1,
        'appVersion': '1.0.0',
        'signed': <String, dynamic>{
          'created': '20240101',
          'appId': 'com.pulseremote.app',
          'vendorId': 'com.pulseremote',
          'localizedAppNames': <String, String>{
            '': 'PulseRemote',
            'en-US': 'PulseRemote',
          },
          'localizedVendorNames': <String, String>{
            '': 'PulseRemote',
          },
          'permissions': List<String>.from(permissions),
          'serial': '2f930e2d2cfe083771f68e4fe7bb07',
        },
        'permissions': List<String>.from(permissions),
        'signatures': <Map<String, dynamic>>[
          <String, dynamic>{
            'signatureVersion': 1,
            'signature':
                'eyJhbGdvcml0aG0iOiJSU0EtU0hBMjU2Iiwia2V5SWQiOiJ0ZXN0LXNpZ25pbmctY2VydCIsInNpZ25hdHVyZVZlcnNpb24iOjF9',
          },
        ],
      },
    };
    if (clientKey != null && clientKey.isNotEmpty) {
      payload['client-key'] = clientKey;
    }
    return payload;
  }
}
