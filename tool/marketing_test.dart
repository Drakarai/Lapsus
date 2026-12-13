// Capturas para enseñar la app (redes, presentaciones):
//   flutter test tool/marketing_test.dart --update-goldens
// Quedan en tool/goldens/marketing/ (no se suben al repositorio).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lapsus/app.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:lapsus/data/database.dart';
import 'package:lapsus/logic/dates.dart';
import 'package:lapsus/models/item.dart';
import 'package:lapsus/models/priority.dart';
import 'package:lapsus/models/recurrence.dart';
import 'package:lapsus/state/app_state.dart';
import 'package:lapsus/ui/screens/reminder_screen.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _loadFonts() async {
  final manrope = FontLoader('Manrope');
  for (final w in ['400Regular', '500Medium', '600SemiBold', '700Bold', '800ExtraBold']) {
    manrope.addFont(rootBundle.load('assets/fonts/Manrope_$w.ttf'));
  }
  await manrope.load();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/root/flutter';
  final icons = File('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
    await loader.load();
  }
}

var _n = 0;

Future<AppState> _seed(String theme, ThemeMode mode) async {
  sqfliteFfiInit();
  final db = await LapsusDatabase.open(
      path: 'file:mk${_n++}?mode=memory&cache=shared', factory: databaseFactoryFfiNoIsolate);
  final s = AppState(db);
  await s.load();
  final now = DateTime.now();
  final today = dateOnly(now);
  DateTime at(int days, int h, [int m = 0]) => DateTime(today.year, today.month, today.day + days, h, m);
  // Las cosas de hoy, siempre después de la hora actual para que no salgan
  // atenuadas como pasadas.
  final later = now.hour < 20 ? now.hour + 1 : 21;
  Item it(String title, String cat, Priority p, DateTime start,
          {ItemKind kind = ItemKind.event, bool allDay = false, Recurrence? r}) =>
      Item(
        id: newId(),
        title: title,
        categoryId: cat,
        priority: p,
        kind: kind,
        allDay: allDay,
        start: start,
        recurrence: r,
        createdAt: now,
      );
  final items = [
    it('Tomar la pastilla', 'health', Priority.critical, DateTime(2026, 1, 1, 9),
        kind: ItemKind.task, r: const Recurrence(frequency: Frequency.daily)),
    it('Pagar el recibo de la luz', 'payments', Priority.important, addDays(today, -2),
        kind: ItemKind.task, allDay: true),
    it('Llamar al seguro del coche', 'payments', Priority.important, at(0, later, 0), kind: ItemKind.task),
    it('Dentista', 'health', Priority.important, at(0, later < 22 ? later + 1 : 22, 30)),
    it('Sacar la basura', 'home', Priority.normal, DateTime(2026, 1, 5, 22),
        kind: ItemKind.task, r: const Recurrence(frequency: Frequency.weekly, weekdays: {1, 3, 5, 7})),
    it('Viaje a Valencia', 'social', Priority.important, at(1, 8)).copyWith(checklist: const [
      CheckEntry('DNI', done: true),
      CheckEntry('Cargador del móvil'),
      CheckEntry('Billetes del tren'),
    ]),
    it('Cumpleaños de Laura', 'birthday', Priority.important, DateTime(1996, today.month, today.day + 2),
            allDay: true, r: const Recurrence(frequency: Frequency.yearly))
        .copyWith(sinceYear: 1996),
    it('Clase de inglés', 'work', Priority.normal, DateTime(2026, 1, 6, 18, 30),
        r: const Recurrence(frequency: Frequency.weekly, weekdays: {2, 4})),
    it('Cena con amigos', 'social', Priority.normal, at(3, 21, 30)),
    it('Entregar el trabajo de fin de grado', 'work', Priority.critical, at(5, 10), kind: ItemKind.task),
    it('Revisión del coche', 'home', Priority.important, at(9, 9, 30)),
    it('Mirar vuelos para Navidad', 'other', Priority.none, at(4, 19), kind: ItemKind.task),
  ];
  for (final i in items) {
    await s.saveItem(i);
  }
  await s.toggleDone(s.onDay(today).firstWhere((o) => o.item.title == 'Tomar la pastilla'));
  await s.updateSettings(s.settings.copyWith(themeId: theme, themeMode: mode, onboardingDone: true));
  return s;
}

void main() {
  setUpAll(() async {
    // ignore: invalid_use_of_visible_for_testing_member
    PackageInfo.setMockInitialValues(
        appName: 'Lapsus', packageName: 'com.lapsusapp.lapsus', version: '1.0.10', buildNumber: '10', buildSignature: '');
    Intl.defaultLocale = 'es';
    await initializeDateFormatting('es');
    await _loadFonts();
  });

  Future<void> shoot(WidgetTester tester, String name, String theme, ThemeMode mode,
      {Future<void> Function(WidgetTester t)? then}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final state = await tester.runAsync(() => _seed(theme, mode));
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state!, child: const LapsusApp()));
    await tester.pumpAndSettle();
    if (then != null) await then(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/marketing/$name.png'));
  }

  testWidgets('hoy', (t) => shoot(t, '1_hoy', 'tinta', ThemeMode.light));

  testWidgets('escribir con fechas', (t) => shoot(t, '2_frases', 'tinta', ThemeMode.light, then: (t) async {
        await t.tap(find.byTooltip('Nuevo'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'Dentista mañana a las 5');
        await t.pumpAndSettle();
      }));

  testWidgets('importancia', (t) => shoot(t, '3_importancia', 'tinta', ThemeMode.light, then: (t) async {
        await t.tap(find.byTooltip('Nuevo'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'Tomar la pastilla');
        await t.tap(find.text('Salud'));
        await t.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
      }));

  testWidgets('calendario', (t) => shoot(t, '4_calendario', 'tinta', ThemeMode.dark, then: (t) async {
        await t.tap(find.text('Calendario'));
        await t.pumpAndSettle();
      }));

  testWidgets('aviso', (t) => shoot(t, '5_aviso', 'tinta', ThemeMode.dark, then: (t) async {
        final ctx = t.element(find.byType(HomeShell));
        final state = Provider.of<AppState>(ctx, listen: false);
        final tomorrow = DateTime.now().add(const Duration(days: 1));
        final o = state.onDay(tomorrow).firstWhere((o) => o.item.title == 'Viaje a Valencia');
        Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => ReminderScreen(itemId: o.item.id, dayKey: dateKey(o.start))));
        await t.pumpAndSettle();
      }));
}
