import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app_shell.dart';
import 'app/providers.dart';
import 'app/theme/doros_theme.dart';

/// Direction 3 테마(라이트/다크, 기본은 시스템 · 시간 탭 달 버튼으로 바꿈) + [AppShell].
class ShipTimeApp extends ConsumerWidget {
  const ShipTimeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
        title: '도로스',
        debugShowCheckedModeBanner: false,
        theme: buildDorosTheme(Brightness.light),
        darkTheme: buildDorosTheme(Brightness.dark),
        themeMode: ref.watch(themeModeProvider),
        home: const AppShell(),
      );
}
