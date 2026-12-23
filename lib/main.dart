import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pulse_remote/app.dart';
import 'package:pulse_remote/core/storage/tv_storage.dart';
import 'package:pulse_remote/state/remote_controller.dart';
import 'package:pulse_remote/ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations(
    const <DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ],
  );

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );

  final SecureTvStorage storage = SecureTvStorage();
  final RemoteController controller = RemoteController(storage: storage);
  unawaited(controller.init());

  runApp(
    PulseRemoteApp(
      controller: controller,
      ownsController: true,
    ),
  );
}
