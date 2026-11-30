import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaku_frontend/l10n/app_localizations.dart';

void main() {
  test('both languages define the same keys, without repeating them', () {
    final seen = <String>{};
    for (final group in AppLocalizations.groups) {
      expect(group['es']!.keys.toSet(), group['en']!.keys.toSet());
      for (final key in group['en']!.keys) {
        expect(seen.add(key), isTrue, reason: 'repeated key $key');
      }
    }
  });

  test('translates, fills placeholders and shows unknown keys', () {
    const spanish = AppLocalizations(Locale('es', '419'));
    expect(spanish.tr('common.retry'), 'Reintentar');
    expect(spanish.tr('operator.lastReading', {'time': '10:00'}),
        'Última lectura: 10:00');
    expect(spanish.tr('missing.key'), 'missing.key');
  });

  testWidgets('a Spanish device gets Spanish and others get English',
      (tester) async {
    for (final entry in {
      const Locale('es', 'PE'): 'Reintentar',
      const Locale('fr', 'FR'): 'Retry',
    }.entries) {
      tester.platformDispatcher.localesTestValue = [entry.key];
      await tester.pumpWidget(WidgetsApp(
        key: ValueKey(entry.key),
        color: const Color(0xFF000000),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [AppLocalizations.delegate],
        builder: (context, _) => Text(context.tr('common.retry')),
      ));
      expect(find.text(entry.value), findsOneWidget);
    }
    tester.platformDispatcher.clearLocalesTestValue();
  });
}
