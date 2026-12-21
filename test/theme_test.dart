import 'dart:convert';
import 'dart:ui' as ui;

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const boundary = Key('app');

  Future<AppState> start(
    WidgetTester tester, [
    Map<String, Object> saved = const {},
  ]) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      'alu_migrated_v2': true,
      'alu_notif_asked': true,
      'alu_name': 'Sam',
      'alu_items': jsonEncode([
        LifeItem(
          id: 'note',
          type: ItemType.note,
          title: 'Books to read',
          category: 'Notes',
          content: 'A short list',
          createdAt: DateTime(2026, 1, 5),
        ).toJson(),
      ]),
      ...saved,
    });
    final state = AppState();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: AppRoot(state: state),
      ),
    );
    await tester.pumpAndSettle();
    return state;
  }

  Future<Uint8List> pixels(WidgetTester tester) async {
    await tester.pumpAndSettle();
    final render = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(boundary),
    );
    return (await tester.runAsync(() async {
      final image = await render.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;
  }

  testWidgets('Light is the default, also after a removed theme', (
    tester,
  ) async {
    expect((await start(tester)).themeKey, 'light');
    await tester.pumpWidget(const SizedBox());
    expect((await start(tester, {'alu_theme': 'aurora'})).themeKey, 'light');
    await tester.pumpWidget(const SizedBox());
    expect((await start(tester, {'alu_theme': 'dark'})).themeKey, 'dark');
  });

  testWidgets('Appearance offers Light and Dark and switches at once', (
    tester,
  ) async {
    final state = await start(tester);
    await tester.tap(find.byTooltip('Profile').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('Light'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(state.themeKey, 'dark');
    expect(
      Theme.of(tester.element(find.text('Dark'))).brightness,
      Brightness.dark,
    );
  });

  for (final tab in ['Home', 'Library', 'AI', 'Tasks', 'Profile']) {
    testWidgets('$tab tab repaints fully on a theme change', (tester) async {
      final state = await start(tester);
      await tester.tap(find.byTooltip(tab).last);
      final light = await pixels(tester);
      await state.setTheme('dark');
      final dark = await pixels(tester);
      await tester.pumpWidget(const SizedBox());
      await start(tester, {'alu_theme': 'dark'});
      await tester.tap(find.byTooltip(tab).last);
      final fresh = await pixels(tester);
      expect(listEquals(light, dark), isFalse);
      expect(listEquals(dark, fresh), isTrue);
    });
  }

  for (final (route, argument) in <(String, Object?)>[
    ('/ai-focus', null),
    ('/tasks-page', null),
    ('/library-page', null),
    ('/notes-page', null),
    ('/note-edit', 'note'),
    ('/note-new', null),
    ('/reminders-page', null),
    ('/reminder-new', null),
    ('/scan', null),
    ('/upload', null),
    ('/task-new', null),
    ('/search', null),
    ('/convert', null),
    ('/sign-in', null),
    ('/log-in', null),
    ('/sign-up', null),
    ('/confirm-email', null),
    ('/recent', null),
    ('/document', 'note'),
    ('/category', ItemType.note),
  ]) {
    testWidgets('$route repaints fully on a theme change', (tester) async {
      final state = await start(tester);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      Future<Uint8List> open() async {
        navigator.pushNamed(route, arguments: argument);
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        return pixels(tester);
      }

      final light = await open();
      await state.setTheme('dark');
      final switched = await pixels(tester);
      navigator.pop();
      await tester.pumpAndSettle();
      final fresh = await open();
      expect(listEquals(light, switched), isFalse);
      expect(listEquals(switched, fresh), isTrue);
    });
  }
}
