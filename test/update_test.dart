import 'package:ai_life_utility/data/app_state.dart';
import 'package:ai_life_utility/data/scope.dart';
import 'package:ai_life_utility/features/profile/update_tile.dart';
import 'package:ai_life_utility/services/update_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UpdateCheckResult release(String tag, List<String> names, {String? urlTag, String? abi}) =>
    UpdateService.evaluateRelease({
      'tag_name': tag,
      'body': 'Notes',
      'assets': [
        for (final name in names)
          {
            'name': name,
            'browser_download_url': 'https://github.com/${UpdateService.repo}'
                '/releases/download/${urlTag ?? tag}/$name',
          },
      ],
    }, '1.1.0', '5000', abi: abi);

void main() {
  test('only newer versions count as updates', () {
    expect(release('v1.1.0', []), isA<UpdateUpToDate>());
    expect(release('v1.0.0', []), isA<UpdateUpToDate>());
    expect(release('v1.1.0+5000', []), isA<UpdateUpToDate>());
    expect(release('v1.1.0+5001', []), isA<UpdateAvailable>());
    expect(release('v1.10.0', []), isA<UpdateAvailable>());
    expect(release('latest', []), isA<UpdateCheckError>());
  });

  test('picks the smaller APK made for this phone', () {
    String url(String abi) => (release('v1.2.0', [
      'Auvia-v1.2.0-arm64-v8a.apk',
      'Auvia-v1.2.0-armeabi-v7a.apk',
      'Auvia-v1.2.0-universal.apk',
    ], abi: abi) as UpdateAvailable).downloadUrl;
    expect(url('arm64-v8a'), endsWith('/Auvia-v1.2.0-arm64-v8a.apk'));
    expect(url('armeabi-v7a'), endsWith('/Auvia-v1.2.0-armeabi-v7a.apk'));
    expect(url('x86_64'), endsWith('/Auvia-v1.2.0-universal.apk'));
  });

  test('picks the universal APK, else falls back to the release page', () {
    final universal = release('v1.2.0', [
      'Auvia-v1.2.0-arm64-v8a.apk',
      'Auvia-v1.2.0-universal.apk',
    ]) as UpdateAvailable;
    expect(universal.isApk, isTrue);
    expect(universal.downloadUrl, endsWith('/Auvia-v1.2.0-universal.apk'));

    final old = release('v1.2.0', ['app-arm64-v8a-release.apk', 'app-release.apk'])
        as UpdateAvailable;
    expect(old.downloadUrl, endsWith('/app-release.apk'));

    final split = release('v1.2.0', ['a-arm64.apk', 'a-x86_64.apk'])
        as UpdateAvailable;
    expect(split.isApk, isFalse);
    expect(split.downloadUrl, endsWith('/releases/tag/v1.2.0'));
  });

  test('ignores APKs that belong to another release', () {
    final result = release('v1.2.0', ['universal.apk'], urlTag: 'v0.9.0')
        as UpdateAvailable;
    expect(result.isApk, isFalse);
  });

  Future<void> pump(WidgetTester tester, UpdateCheckResult result) =>
      tester.pumpWidget(AppScope(
        state: AppState(),
        child: MaterialApp(
          home: Scaffold(body: UpdateTile(check: () async => result)),
        ),
      ));

  testWidgets('offers the download when an update exists', (tester) async {
    await pump(tester, release('v1.2.0', ['universal.apk']));
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.text('v1.1.0  →  v1.2.0'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Download'), findsNothing);
  });

  testWidgets('reports up to date and network errors', (tester) async {
    await pump(tester, const UpdateUpToDate(currentVersion: '1.1.0'));
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.textContaining('latest version'), findsOneWidget);

    await pump(tester, const UpdateCheckError(UpdateFailure.network));
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not connect'), findsOneWidget);
  });
}
