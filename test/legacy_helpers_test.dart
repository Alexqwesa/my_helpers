import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locale_switcher/locale_switcher.dart';
import 'package:my_helpers/features/directional_tooltip.dart';
import 'package:my_helpers/features/file_helpers.dart';
import 'package:my_helpers/features/init.dart';
import 'package:my_helpers/features/l10n/locale_switch_widget.dart';
import 'package:my_helpers/features/string_extensions.dart';
import 'package:my_helpers_flutter/material_compat.dart';
import 'package:my_helpers_flutter/my_helpers_flutter.dart' as shared;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('legacy imports expose the shared helpers', () {
    expect(DirectionalTooltip, shared.DirectionalTooltip);
    expect(safeFileNamePart('Tiếng Việt / Тест'), 'Tieng_Viet_Test');
    expect('abcdef'.safeSubstring(-1, 2), 'ab...');
  });

  testWidgets('legacy picker follows width and saved language changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LangsForSwitcher.name: ['English', 'Tiếng Việt'],
    });
    await init();
    addTearDown(locator.reset);
    LocaleSwitcher.readLocales([const Locale('en'), const Locale('vi')]);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.physicalSize = const Size(500, 800);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: LocaleSwitchWidget())),
      ),
    );
    await tester.pumpAndSettle();

    LocaleSwitcher picker() =>
        tester.widget<LocaleSwitcher>(find.byType(LocaleSwitcher));
    expect(picker().type, LocaleSwitcherType.iconButton);
    tester.view.physicalSize = const Size(800, 800);
    await tester.pumpAndSettle();
    expect(picker().type, LocaleSwitcherType.custom);
    expect(picker().showOsLocale, isFalse);

    final scope = ProviderScope.containerOf(
      tester.element(find.byType(LocaleSwitchWidget)),
      listen: false,
    );
    scope.read(langsForSwitcherProvider.notifier).remove('Tiếng Việt');
    await tester.pumpAndSettle();
    expect(picker().type, LocaleSwitcherType.iconButton);
    expect(locator<SharedPreferences>().getStringList(LangsForSwitcher.name), [
      'English',
    ]);
  });
}
