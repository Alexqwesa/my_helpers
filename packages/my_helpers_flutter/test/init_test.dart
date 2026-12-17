import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'startup loads preferences and initializes the language order',
    () async {
      SharedPreferences.setMockInitialValues({'sample': 'saved'});
      addTearDown(locator.reset);

      await init();

      expect(locator<SharedPreferences>().getString('sample'), 'saved');
      expect(preferredAlocLangs(), isEmpty);
      expect(aloc('Hello|Xin chào|Привет', langCode: 'vi'), 'Xin chào');
    },
  );
}
