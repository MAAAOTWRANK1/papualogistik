import 'package:flutter/material.dart';

import 'data/db_factory.dart';
import 'data/local_store.dart';
import 'state/app_state.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(LocalStore(await bukaDatabase()));
  await state.muat();
  runApp(PapuaApp(state: state));
}
