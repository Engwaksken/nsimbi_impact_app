import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nsimbi_impact/app.dart';
import 'package:nsimbi_impact/l10n/l10n.dart';
import 'package:nsimbi_impact/l10n/lg.dart';
import 'package:nsimbi_impact/l10n/sw.dart';

import 'fakes.dart';

List<String> placeholders(String s) => RegExp(r'\{\w+\}').allMatches(s).map((m) => m.group(0)!).toList()..sort();

void main() {
  tearDown(() => debugSetLanguage(AppLanguage.en));

  test('a phrase with no translation shows in English', () {
    debugSetLanguage(AppLanguage.lg);
    expect(t('A phrase nobody translated'), 'A phrase nobody translated');
    expect(t('Balance {amount}', {'amount': 'UGX 5,000'}), 'Balance UGX 5,000');
  });

  test('translations are used and values filled in', () {
    debugSetLanguage(AppLanguage.sw);
    expect(t('Home'), 'Nyumbani');
    debugSetLanguage(AppLanguage.lg);
    expect(t('Home'), 'Awaka');
    debugSetLanguage(AppLanguage.en);
    expect(t('Home'), 'Home');
  });

  test('every translation keeps the same {placeholders} as the English', () {
    for (final table in [luganda, swahili]) {
      table.forEach((english, text) => expect(placeholders(text), placeholders(english), reason: english));
    }
  });

  test('an unknown saved language falls back to English', () {
    expect(AppLanguage.fromCode('xx'), AppLanguage.en);
    expect(AppLanguage.fromCode(null), AppLanguage.en);
    expect(AppLanguage.fromCode('lg'), AppLanguage.lg);
  });

  testWidgets('the language can be changed on the sign-in screen and is remembered', (tester) async {
    final rig = TestRig();
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    expect(find.text('Empowering Women in Business'), findsOneWidget);

    await tester.tap(find.byKey(const Key('language-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('language-lg')));
    await tester.pumpAndSettle();
    expect(find.text('Okuyamba Abakazi mu Busuubuzi'), findsOneWidget);
    expect(rig.languageStore.code, 'lg');

    await tester.tap(find.byKey(const Key('language-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('language-sw')));
    await tester.pumpAndSettle();
    expect(find.text('Kuwawezesha Wanawake Katika Biashara'), findsOneWidget);
  });

  testWidgets('a saved language is used from the first screen', (tester) async {
    final rig = TestRig();
    rig.languageStore.code = 'sw';
    await rig.services.language.load();
    rig.services.auth.start();
    await tester.pumpWidget(NsimbiApp(services: rig.services));
    await tester.pumpAndSettle();
    expect(find.text('Kuwawezesha Wanawake Katika Biashara'), findsOneWidget);
  });
}
