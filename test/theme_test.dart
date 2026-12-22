import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/core/theme.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const boundary = Key('app');

  Future<AppState> start(
    WidgetTester tester, [
    Map<String, Object> saved = const {},
  ]) async {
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

  testWidgets('Light is the default and saved themes are kept', (tester) async {
    expect((await start(tester)).themeKey, 'light');
    for (final (saved, expected) in [
      ('gone', 'light'),
      for (final theme in palettes.keys) (theme, theme),
    ]) {
      await tester.pumpWidget(const SizedBox());
      expect((await start(tester, {'alu_theme': saved})).themeKey, expected);
    }
  });

  testWidgets('Appearance offers every theme and switches at once', (
    tester,
  ) async {
    final state = await start(tester);
    await tester.tap(find.byTooltip('Profile').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    for (final (name, theme) in [
      ('Dark', 'dark'),
      ('Aurora', 'aurora'),
      ('Midnight', 'midnight'),
      ('Neon purple', 'neon'),
      ('Emerald', 'emerald'),
      ('Electric blue', 'electric'),
      ('Light', 'light'),
    ]) {
      await tester.ensureVisible(find.text(name));
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(state.themeKey, theme);
      final shown = Theme.of(tester.element(find.text(name)));
      expect(shown.scaffoldBackgroundColor, palettes[theme]!.bg);
      expect(shown.brightness == Brightness.light, theme == 'light');
    }
  });

  test('text can be read in every theme', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
    }

    for (final MapEntry(:key, value: p) in palettes.entries) {
      for (final back in [p.bg, p.surface, p.surfaceAlt]) {
        expect(contrast(p.textPrimary, back), greaterThan(7), reason: key);
        expect(contrast(p.textSecondary, back), greaterThan(4.5), reason: key);
        expect(contrast(p.textFaint, back), greaterThan(3.7), reason: key);
        expect(contrast(p.accentSoft, back), greaterThan(4.5), reason: key);
      }
      for (final color in p.aiGrad) {
        expect(contrast(Colors.white, color), greaterThan(2.5), reason: key);
      }
    }
  });

  for (final tab in ['Home', 'Library', 'AI', 'Tasks', 'Profile']) {
    testWidgets('$tab tab repaints fully in every theme', (tester) async {
      final state = await start(tester);
      await tester.tap(find.byTooltip(tab).last);
      final seen = [await pixels(tester)];
      for (final theme in palettes.keys.skip(1)) {
        await state.setTheme(theme);
        final switched = await pixels(tester);
        expect(seen.any((old) => listEquals(old, switched)), isFalse);
        seen.add(switched);
      }
      for (final (index, theme) in palettes.keys.indexed.skip(1)) {
        await tester.pumpWidget(const SizedBox());
        await start(tester, {'alu_theme': theme});
        await tester.tap(find.byTooltip(tab).last);
        expect(listEquals(await pixels(tester), seen[index]), isTrue);
      }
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
