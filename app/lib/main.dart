import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'data/db_factory.dart';
import 'data/local_store.dart';
import 'state/app_state.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(LocalStore(await bukaDatabase()));
  await state.muat();

  // Global Error Handler: tangkap error UI dan async tak terduga,
  // simpan ringkasannya secara lokal agar mudah didiagnosis di lapangan.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    unawaited(state.simpanGalatFatal(details.exceptionAsString()));
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    unawaited(state.simpanGalatFatal('$error'));
    return true;
  };

  ErrorWidget.builder = (FlutterErrorDetails details) =>
      LayarPemulihanGalat(ringkasan: details.exceptionAsString());

  runApp(PapuaApp(state: state));
}
