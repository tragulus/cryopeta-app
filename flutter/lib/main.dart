import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/actions.dart';
import 'src/consts.dart';
import 'src/i18n.dart';
import 'src/migrate.dart';
import 'src/model.dart';
import 'src/store.dart';
import 'src/sync.dart';
import 'src/updater.dart';
import 'src/excel_io.dart';
import 'ui/box.dart';
import 'ui/common.dart';
import 'ui/flows.dart';
import 'ui/label_page.dart';
import 'ui/storage.dart';
import 'ui/home.dart';
import 'ui/intro.dart';
import 'ui/settings.dart';

final Map<String, String> _demo = {};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.init();
  for (final l in ['id', 'en']) {
    try {
      _demo[l] = await rootBundle.loadString('assets/demo_$l.json');
    } catch (_) {}
  }
  demoLabFactory = () {
    final s = _demo[lang] ?? _demo['id'];
    return s == null ? null : (jsonDecode(s) as Map).cast<String, dynamic>() as J;
  };
  store.onToast = (m, {bool undo = false}) => showToast(m, undo: undo);
  store.afterSave = gsync.queue;
  await Updater.i.loadVersion();
  if (kIsWeb) await _webPreview();
  runApp(const CryoPeta());
}

/// Pratinjau web (CI): ?demo=1&lang=en&theme=dark&tab=2&set=1&shot=prep
final Map<String, String> _q = kIsWeb ? Uri.base.queryParameters : const {};

Future<void> _webPreview() async {
  if (_q['lang'] != null) await store.setLang(_q['lang']!);
  if (_q['theme'] != null) await store.setTheme(_q['theme']!);
  if (_q['demo'] == '1' && !store.hasData) {
    await store.prefs.setString(K.intro, '1');
    await store.setUser('Rina');
    newLab(isEn ? 'Molecular Biology Lab' : 'Lab Biologi Molekuler', 'sample');
  }
  homeTab.value = int.tryParse(_q['tab'] ?? '') ?? 0;
  settingsTab = int.tryParse(_q['set'] ?? '') ?? 0;
}

void _webShot(BuildContext c) {
  final shot = _q['shot'];
  if (shot == null || !store.hasData) return;
  final l = store.lab;
  final bx = l.boxes().where((x) => x.b.count > 0 && !x.u.isBench).toList();
  switch (shot) {
    case 'prep':
      push(c, const PrepFlow());
    case 'quick':
      push(c, const QuickAdd());
    case 'box':
      if (bx.isNotEmpty) push(c, BoxScreen(bx.first.b.id));
    case 'sample':
      if (bx.isNotEmpty) {
        push(c, BoxScreen(bx.first.b.id, pos: bx.first.b.filledPositions().first));
      }
    case 'unit':
      if (l.units.isNotEmpty) push(c, UnitScreen(l.units.first.id));
    case 'unitform':
      push(c, const UnitForm());
    case 'label':
      if (bx.isNotEmpty) {
        final b = bx.first.b;
        push(c, LabelPage(targets: [for (final p in b.filledPositions()) LabelTarget.sample(b, p, b.samples[p]!)], title: 'Cetak label'));
      }
    case 'history':
      push(c, const HistoryScreen());
    case 'types':
      push(c, const TypesScreen());
    case 'intro':
      push(c, const IntroScreen(replay: true));
  }
}

ThemeData _theme(Brightness b, int seed) {
  final cs = ColorScheme.fromSeed(seedColor: Color(seed), brightness: b);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(centerTitle: false, scrolledUnderElevation: 1, backgroundColor: cs.surface),
    cardTheme: CardThemeData(elevation: 0, color: cs.surfaceContainerLow, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    chipTheme: const ChipThemeData(labelPadding: EdgeInsets.symmetric(horizontal: 4)),
  );
}

class CryoPeta extends StatelessWidget {
  const CryoPeta({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (c, _) {
        final a = accents.firstWhere((x) => x.key == store.accentKey, orElse: () => accents.first);
        return MaterialApp(
          title: 'CryoPeta',
          debugShowCheckedModeBanner: false,
          navigatorKey: navKey,
          scaffoldMessengerKey: msgKey,
          themeMode: store.themeMode,
          theme: _theme(Brightness.light, a.light),
          darkTheme: _theme(Brightness.dark, a.dark),
          locale: Locale(lang),
          home: const Root(),
        );
      },
    );
  }
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  late bool migrating = needsMigration;
  StreamSubscription<Uri>? _links;
  String? _pendingLink;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!kIsWeb) {
      try {
        final al = AppLinks();
        al.getInitialLink().then((u) {
          if (u != null) _link(u.toString());
        });
        _links = al.uriLinkStream.listen((u) => _link(u.toString()));
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _links?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.detached) {
      if (store.hasData) store.flush();
    } else if (s == AppLifecycleState.resumed && store.hasData) {
      _checkUpdate();
    }
  }

  void _link(String u) {
    if (!u.contains('#k=') && !u.contains('k=')) return;
    if (!store.hasData || migrating) {
      _pendingLink = u;
      return;
    }
    final c = navKey.currentContext;
    if (c != null) openBoxCode(c, u);
  }

  Future<void> _checkUpdate() async {
    final v = await Updater.i.autoCheck();
    final c = navKey.currentContext;
    if (v != null && c != null && c.mounted) await showUpdateDialog(c, v);
  }

  void _afterStart() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_pendingLink != null) {
        final u = _pendingLink!;
        _pendingLink = null;
        _link(u);
      }
      final c0 = navKey.currentContext;
      if (c0 != null) _webShot(c0);
      if (gsync.url.isNotEmpty) unawaited(gsync.sync(false));
      await _checkUpdate();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (migrating) return LegacyMigration(onDone: () => setState(() => migrating = false));
    return Watch((_) {
      if (!store.hasData) {
        _started = false;
        return store.prefs.getString(K.intro) == null ? const IntroScreen() : const StartScreen();
      }
      _afterStart();
      return const HomeShell();
    });
  }
}
