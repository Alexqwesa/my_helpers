import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart';

class _BrokenRecord {
  String get name => 'Direct name';
  Object get translations => throw StateError('private error marker');

  @override
  String toString() => 'private record marker';
}

void main() {
  const en = {'lang': 'en', 'name': 'English', 'shortName': 'EN'};
  const ru = {'lang': 'ru', 'name': 'Russian', 'description': 'RU details'};
  for (final (shape, translations) in [
    ('keyed map', {'ru': ru, 'en': en}),
    ('Russian first', [ru, en]),
    ('English first', [en, ru]),
  ]) {
    test('display fields follow language and field fallbacks for $shape', () {
      final record = {'translations': translations};
      expect(getName(record, lang: 'ru'), 'Russian');
      expect(getName(record, lang: 'vi'), 'English');
      expect(getShortName(record, lang: 'vi'), 'EN');
      expect(getDescription(record, lang: 'vi'), 'RU details');
      expect(getTranslationOrNull(record, 'vi'), isNull);
      expect(
        getTranslation(record, 'vi'),
        translations is List ? translations.first : null,
      );

      registerAlocLangOrder(AlocLangOrder(['vi', 'en', 'ru']));
      addTearDown(() => registerAlocLangOrder(AlocLangOrder([])));
      expect(getName(record, lang: 'ru'), 'English / Russian');
      expect(getShortName(record, lang: 'ru'), 'EN / Russian');
      expect(getDescription(record, lang: 'ru'), 'English / RU details');
    });
  }

  test('display helpers retain direct fields and name fallbacks', () {
    final record = {
      'translations': [en],
      'description': 'Direct description',
    };
    expect(getDescription(record, lang: 'vi'), 'Direct description');
    expect(
      getDescription({
        'translations': [en],
      }, lang: 'vi'),
      'English',
    );
    expect(getShortName({'name': 'Direct name'}, lang: 'vi'), 'Direct name');
  });

  for (final enabled in [true, false]) {
    test('translation errors respect diagnostics enabled=$enabled', () {
      final console = <String>[];
      final originalPrint = debugPrint;
      debugPrint = (message, {wrapWidth}) => console.add(message ?? '');
      AppDiagnostics.configure(enabled: enabled);
      AppDiagnostics.clear();
      addTearDown(() {
        debugPrint = originalPrint;
        AppDiagnostics.configure(enabled: true);
        AppDiagnostics.clear();
      });

      final record = _BrokenRecord();
      expect(getTranslation(record, 'vi'), isNull);
      expect(getName(record, lang: 'vi'), 'Direct name');
      expect(getShortName(record, lang: 'vi'), 'Direct name');
      expect(getDescription(record, lang: 'vi'), 'Direct name');
      expect(console, isEmpty);
      expect(appTalker.history, hasLength(enabled ? 4 : 0));
      final history = AppDiagnostics.exportText();
      if (enabled) expect(history, contains('translation.lookup_failed'));
      expect(history, isNot(contains('private record marker')));
      expect(history, isNot(contains('private error marker')));
    });
  }

  test('ordinary missing translations leave diagnostics quiet', () {
    AppDiagnostics.clear();
    expect(getTranslation(Object(), 'en'), isNull);
    expect(getName({'name': 'Label'}, lang: 'en'), 'Label');
    expect(appTalker.history, isEmpty);
  });
}
