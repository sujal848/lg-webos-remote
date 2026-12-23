import 'package:pulse_remote/core/models/tv_models.dart';

abstract class TvClientInterface {
  Stream<TvState> get stateStream;
  TvState get currentState;

  Future<String?> connect({
    required TvDevice device,
    String? existingClientKey,
    void Function(ConnectionStatus status, String? message)? onStatus,
  });

  Future<void> disconnect();
  Future<void> sendButton(TvButton button);
  Future<void> movePointer(double dx, double dy, {bool dragging = false});
  Future<void> clickPointer();
  Future<void> scrollPointer(double dx, double dy);

  Future<void> insertText(String text, {bool replace = false});
  Future<void> sendEnterKey();
  Future<void> deleteCharacters({int count = 1});

  Future<void> setVolume(int level);
  Future<void> setMute(bool muted);
  Future<void> setSoundOutput(SoundOutput output);

  Future<void> launchApp(String appId);
  Future<void> switchInput(String inputId);
  Future<void> openChannel(String channelId);

  Future<void> turnOff();
  Future<void> setScreenOff(bool off);
  Future<void> createToast(String message);

  Future<void> refreshCatalog();
  void dispose();
}
