import 'package:my_helpers_dart/my_helpers_dart.dart';
import 'package:test/test.dart';

void main() {
  group('safeSubstring', () {
    test('clamps both bounds and marks only a truncated suffix', () {
      expect('abcdef'.safeSubstring(-2, 3), 'abc...');
      expect('abcdef'.safeSubstring(2, 4), 'cd...');
      expect('abcdef'.safeSubstring(2, 6), 'cdef');
      expect('abcdef'.safeSubstring(-1, 10), 'abcdef');
    });

    test('returns no ellipsis for an empty or reversed slice', () {
      expect(''.safeSubstring(-1, 1), isEmpty);
      expect('abc'.safeSubstring(-2, -1), isEmpty);
      expect('abc'.safeSubstring(1, 1), isEmpty);
      expect('abc'.safeSubstring(2, 1), isEmpty);
      expect('abc'.safeSubstring(3, 4), isEmpty);
    });
  });

  test('safeMax respects the length limit without adding an ellipsis', () {
    expect('abc'.safeMax(-1), isEmpty);
    expect('abc'.safeMax(0), isEmpty);
    expect('abc'.safeMax(2), 'ab');
    expect('abc'.safeMax(3), 'abc');
    expect('abc'.safeMax(4), 'abc');
  });
}
