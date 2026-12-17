import 'package:animated_toggle_switch/animated_toggle_switch.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:locale_switcher/locale_switcher.dart';
import 'package:my_helpers_flutter/features/init.dart';
import 'package:my_helpers_flutter/features/l10n/locale.dart';
import 'package:my_helpers_flutter/material_compat.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// {@category UI Root}
// final locator = GetIt.instance;

class LangsForSwitcher extends StateNotifier<List<String>> {
  static const name = 'LangsForSwitcher_';

  LangsForSwitcher()
    : super(
        locator<SharedPreferences>().getStringList(name) ??
            ['Русский', 'Tiếng Việt'],
      );

  void add(String loc) {
    if (!state.contains(loc)) {
      state = [...state, loc];
      locator<SharedPreferences>().setStringList(name, state);
    }
  }

  void remove(String loc) {
    if (state.contains(loc)) {
      state = state.where((e) => e != loc).toList();
      locator<SharedPreferences>().setStringList(name, state);
    }
  }
}

final langsForSwitcherProvider =
    StateNotifierProvider<LangsForSwitcher, List<String>>(
      (ref) => LangsForSwitcher(),
    );

class LocaleSwitchWidget extends ConsumerWidget {
  const LocaleSwitchWidget({super.key, this.showAuto = false});

  /// Adds the "auto" entry (the language of the browser or the system) to the languages of [langsForSwitcherProvider].
  /// With it the switch can show that no language was chosen yet; a chosen language is remembered by
  /// `LocaleSwitcher` in the shared preferences, "auto" is remembered as `system`.
  final bool showAuto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const size = .910;
    final langs = ref.watch(langsForSwitcherProvider);
    final compact = MediaQuery.sizeOf(context).width < 600;

    return LocaleSwitcher.custom(
      // LocaleSwitcher builds its list of choices once in initState.
      key: ValueKey(showAuto),
      showOsLocale: showAuto,
      builder: (locales, context) {
        final choices = locales.where((locale) {
          if (locale.name == systemLocale) return showAuto;
          return langs.contains(locale.language);
        }).toList();
        final current = LocaleSwitcher.current;
        // Saved language names may be empty or no longer supported by the app.
        if (compact || choices.length < 2) {
          return IconButton(
            icon: LangIconWithToolTip(
              localeNameFlag: current,
              multiLangCountries: MultiLangCountries.onlyFlag,
            ),
            onPressed: () => _showLocalePicker(context),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SizedBox(
            width: choices.length * 50,
            child: AnimatedToggleSwitch<LocaleName>.rolling(
              values: choices,
              borderWidth: 0,
              height: 48 * size,
              indicatorSize: const Size(48 * size, 48 * size),
              fittingMode: FittingMode.none,
              current: choices.contains(current) ? current : choices.first,
              onChanged: (locale) {
                LocaleSwitcher.current = locale;
              },
              iconBuilder: (lang, foreground) => LangIconWithToolTip(
                multiLangCountries: MultiLangCountries.onlyFlag,
                localeNameFlag: lang,
              ),
              allowUnlistedValues: true,
              loading: false,
              style: ToggleStyle(
                backgroundColor: Colors.black12,
                indicatorColor: context.theme.colorScheme.primaryContainer,
              ),
            ),
          ),
        );
      },
    );
  }

  // The package's iconButton dialog does not forward showOsLocale.
  // Own the dialog so showAuto is respected in compact and fallback pickers.
  Future<void> _showLocalePicker(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width * 0.6,
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: LocaleSwitcher.grid(
          showOsLocale: showAuto,
          multiLangCountries: MultiLangCountries.onlyFlag,
          setLocaleCallBack: (context) => Navigator.of(context).pop(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
      ],
    ),
  );
}
