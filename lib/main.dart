import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'data/store.dart';
import 'services/files.dart';
import 'state/app.dart';
import 'ui/pages.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final dir = await PhoneFiles.root();
    final db = Store.file(File('$dir/printbox.sqlite'));
    final initial = await db.readBook();
    runApp(
      ProviderScope(
        overrides: [
          storeProvider.overrideWithValue(db),
          initialProvider.overrideWithValue(initial),
        ],
        child: const PrintBox(),
      ),
    );
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SelectableText('账本暂时无法打开。已保留原数据，请重启后再试。\n$e'),
            ),
          ),
        ),
      ),
    );
  }
}

class PrintBox extends ConsumerWidget {
  const PrintBox({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(bookProvider).settings;
    ThemeData theme(Brightness mode) {
      final dark = mode == Brightness.dark;
      final color = Color(s.n('theme') == 0 ? 0xfff66a27 : s.n('theme'));
      final p = dark ? const Color(0xff262729) : Colors.white;
      final scheme = ColorScheme.fromSeed(seedColor: color, brightness: mode)
          .copyWith(
            primary: dark ? Color.lerp(color, Colors.white, .25) : color,
            surface: p,
          );
      return ThemeData(
        useMaterial3: true,
        brightness: mode,
        colorScheme: scheme,
        scaffoldBackgroundColor: Color(dark ? 0xff191a1b : 0xfff7f6f3),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          centerTitle: false,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: p,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(44, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
        ),
      );
    }

    return MaterialApp(
      title: '印盒记',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'CN')],
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: s.text('mode') == '深色'
          ? ThemeMode.dark
          : s.text('mode') == '浅色'
          ? ThemeMode.light
          : ThemeMode.system,
      home: const Shell(),
    );
  }
}
