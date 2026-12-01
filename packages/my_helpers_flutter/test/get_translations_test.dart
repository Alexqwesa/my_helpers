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
