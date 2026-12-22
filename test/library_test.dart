import 'dart:convert';

import 'package:ai_life_utility/app.dart';
import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/models.dart';
import 'package:ai_life_utility/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppState> start(
    WidgetTester tester, {
    Map<String, Object> saved = const {},
    Size size = const Size(400, 1000),
  }) async {
    SharedPreferences.setMockInitialValues({
      'alu_migrated_v2': true,
      'alu_notif_asked': true,
      'alu_name': 'Sam',
      'alu_items': jsonEncode([
        for (final (index, title) in ['Beta', 'Alpha', 'Gamma'].indexed)
          LifeItem(
            id: title,
            type: ItemType.note,
            title: title,
            category: 'Notes',
            content: 'Text of $title',
            important: title == 'Alpha',
            createdAt: DateTime(2026, 1, index + 1),
          ).toJson(),
      ]),
      ...saved,
    });
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    final state = AppState();
    await tester.pumpWidget(AppRoot(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openLibrary(WidgetTester tester) =>
      tap(tester, find.byTooltip('Library').last);

  List<String> titles(WidgetTester tester) {
    final found =
        [
          for (final title in ['Alpha', 'Beta', 'Gamma'])
            if (find.text(title).evaluate().isNotEmpty)
              (title, tester.getTopLeft(find.text(title))),
        ]..sort((a, b) {
          final byRow = a.$2.dy.compareTo(b.$2.dy);
          return byRow != 0 ? byRow : a.$2.dx.compareTo(b.$2.dx);
        });
    return [for (final (title, _) in found) title];
  }

  testWidgets('files can be sorted, filtered and shown as a list', (
    tester,
  ) async {
    final state = await start(tester);
    await openLibrary(tester);
    expect(find.text('Text of Beta'), findsOneWidget);
    expect(titles(tester), ['Gamma', 'Alpha', 'Beta']);

    await tap(tester, find.byTooltip('Newest first'));
    await tap(tester, find.text('Name'));
    expect(titles(tester), ['Alpha', 'Beta', 'Gamma']);

    await tap(tester, find.byTooltip('Name'));
    await tap(tester, find.text('Oldest first'));
    expect(titles(tester), ['Beta', 'Alpha', 'Gamma']);

    await tap(tester, find.byTooltip('List view'));
    expect(find.byType(ItemTile), findsNWidgets(3));
    expect(state.libraryGrid, isFalse);

    await tester.ensureVisible(find.text('Important'));
    await tap(tester, find.text('Important'));
    expect(titles(tester), ['Alpha']);
    await tap(tester, find.text('Alpha'));
    expect(find.text('Text of Alpha'), findsOneWidget);
  });

  testWidgets('a removed category keeps its files and can come back', (
    tester,
  ) async {
    final state = await start(tester, size: const Size(1200, 1000));
    await openLibrary(tester);
    await tester.longPress(find.text('Notes'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Remove'));
    expect(find.text('Notes'), findsNothing);
    expect(state.items, hasLength(3));
    expect(find.text('Beta'), findsOneWidget);

    await tap(tester, find.text('New category'));
    await tap(tester, find.text('Notes'));
    expect(state.isCategoryHidden('note'), isFalse);

    await tap(tester, find.text('New category'));
    await tester.enterText(find.byType(TextField).last, 'Travel');
    await tap(tester, find.text('Save'));
    expect(find.text('Travel'), findsOneWidget);
  });

  testWidgets('the menu opens pages, the profile and themes', (tester) async {
    final state = await start(tester);
    final menu = find.byTooltip('Show menu');
    await tap(tester, menu);
    await tap(tester, find.byTooltip('Emerald'));
    expect(state.themeKey, 'emerald');
    await tap(tester, find.text('Reminders'));
    expect(find.text('No reminders'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tap(tester, menu);
    await tap(tester, find.text('Sam').last);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('scan stays in the bottom bar only', (tester) async {
    await start(tester);
    expect(find.byIcon(Symbols.document_scanner_rounded), findsOneWidget);
    expect(find.text('Remind me'), findsOneWidget);
  });
}
