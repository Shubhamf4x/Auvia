import 'dart:convert';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in manifest) {
      final loader = FontLoader(family['family'] as String);
      for (final font in family['fonts'] as List) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });

  Future<AppState> start(
    WidgetTester tester, {
    String theme = 'light',
    double textScale = 1,
  }) async {
    final now = DateTime.now();
    SharedPreferences.setMockInitialValues({
      'alu_migrated_v2': true,
      'alu_notif_asked': true,
      'alu_theme': theme,
      'alu_name': 'A fairly long profile name',
      'alu_items': jsonEncode([
        for (final type in ItemType.values)
          LifeItem(
            id: type.name,
            type: type,
            title: 'A long title for this ${type.label} that must not overflow',
            category: type.label,
            content: 'Some content',
            important: true,
            due: now.add(const Duration(days: 9)),
            amount: type == ItemType.note ? null : 1234567.5,
            currency: type == ItemType.ticket ? 'EUR' : '₹',
            filePath: type == ItemType.receipt ? '/missing.pdf' : null,
            createdAt: now,
          ).toJson(),
      ]),
      'alu_tasks': jsonEncode([
        for (final priority in TaskPriority.values)
          Task(
            id: priority.name,
            title: 'A long ${priority.name} priority task title that wraps',
            priority: priority,
            dueTime: DateTime(now.year, now.month, now.day, 23, 30),
            createdAt: now,
          ).toJson(),
      ]),
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final state = AppState();
    await tester.pumpWidget(AppRoot(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  for (final (theme, scale) in [
    ('dark', 1.0),
    ('light', 1.0),
    ('light', 1.5),
  ]) {
    testWidgets('tabs fit a small phone ($theme, text x$scale)', (
      tester,
    ) async {
      await start(tester, theme: theme, textScale: scale);
      for (final tab in ['Library', 'AI', 'Tasks', 'Profile', 'Home']) {
        await tester.tap(find.byTooltip(tab).last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Show menu'));
      await tester.pumpAndSettle();
      expect(find.text('Reminders'), findsOneWidget);
    });
  }

  testWidgets('pages fit a small phone', (tester) async {
    await start(tester);
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    for (final (route, argument) in [
      ('/document', 'receipt'),
      ('/category', ItemType.ticket),
      ('/notes-page', null),
      ('/note-new', null),
      ('/task-new', null),
      ('/reminders-page', null),
      ('/reminder-new', null),
      ('/scan', null),
      ('/upload', null),
      ('/search', null),
      ('/convert', null),
      ('/recent', null),
      ('/spending', null),
      ('/library-page', null),
      ('/tasks-page', null),
      ('/ai', null),
    ]) {
      navigator.pushNamed(route, arguments: argument);
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('tasks can be completed and deleted', (tester) async {
    final state = await start(tester);
    await tester.tap(find.byTooltip('Tasks').last);
    await tester.pumpAndSettle();
    final first = state.openTasks.first;
    await tester.tap(find.bySemanticsLabel(first.title).first);
    await tester.pumpAndSettle();
    expect(first.done, isTrue);

    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    expect(state.tasks.length, 2);
  });

  testWidgets('back returns to Home before leaving the app', (tester) async {
    await start(tester);
    await tester.tap(find.byTooltip('Profile').last);
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);

    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsNothing);
    expect(find.text('Quick actions'), findsOneWidget);
  });
}
