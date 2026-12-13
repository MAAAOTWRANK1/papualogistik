import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../state/app_state.dart';
import 'agen/agen_home.dart';
import 'kantor/kantor_home.dart';
import 'toko/toko_home.dart';
import 'umum/setup_screen.dart';
import 'umum/widgets.dart';

class PapuaApp extends StatelessWidget {
  final AppState state;
  const PapuaApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'PapuaLogistik Digital',
        debugShowCheckedModeBanner: false,
        theme: buatTema(),
        builder: (context, child) => ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            final lebar = MediaQuery.sizeOf(context).width;
            if (state.peran == Peran.kantor || lebar <= 600) return child!;
            return ColoredBox(
              color: const Color(0xFFE6E2D8),
              child: Center(
                child: Container(
                  width: 460,
                  decoration: const BoxDecoration(boxShadow: [
                    BoxShadow(color: Color(0x22000000), blurRadius: 30),
                  ]),
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        size: Size(460, MediaQuery.sizeOf(context).height)),
                    child: child!,
                  ),
                ),
              ),
            );
          },
        ),
        home: const _Akar(),
      ),
    );
  }
}

class _Akar extends StatelessWidget {
  const _Akar();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (!s.siap) return const SetupScreen();
    return switch (s.peran!) {
      Peran.agen => const AgenHome(),
      Peran.toko => const TokoHome(),
      Peran.kantor => const KantorHome(),
    };
  }
}
