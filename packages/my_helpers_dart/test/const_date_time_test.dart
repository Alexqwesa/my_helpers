import 'package:my_helpers_dart/my_helpers_dart.dart';
import 'package:test/test.dart';

void main() {
  test('local DateTime and wrappers share equality and collection keys', () {
    final native = DateTime.fromMillisecondsSinceEpoch(
      nullDate.millisecondsSinceEpoch,
    );
    final other = ConstDateTime(native.millisecondsSinceEpoch);
    final dates = <DateTime>[native, nullDate, other];
    for (final key in dates) {
      final map = <DateTime, String>{key: 'found'};
      final set = <DateTime>{key};
      for (final value in dates) {
        expect(key == value, isTrue);
        expect(value.hashCode, key.hashCode);
        expect(map[value], 'found');
        expect(set.contains(value), isTrue);
      }
    }
  });

  test(
    'equality distinguishes zones and instants at microsecond precision',
    () {
      final local = DateTime.fromMillisecondsSinceEpoch(
        nullDate.millisecondsSinceEpoch,
      );
      for (final different in [
        local.toUtc(),
        local.add(const Duration(microseconds: 1)),
        ConstDateTime(local.millisecondsSinceEpoch + 1),
      ]) {
        expect(nullDate == different, isFalse);
        expect(different == nullDate, isFalse);
      }
      expect(nullDate.isAtSameMomentAs(local.toUtc()), isTrue);
    },
  );
}
