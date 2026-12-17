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
  Widget build(BuildContext context, ref) {
    const size = .910;
    final langs = ref.watch(langsForSwitcherProvider);
    WidgetsFlutterBinding.ensureInitialized();

    // final width = MediaQueryData.fromView(View.of(context)).size.width;
    final width = MediaQuery.of(context).size.width;
    if (width < 600 || (langs.length == 1 && !showAuto)) {
      return LocaleSwitcher.custom(
        showOsLocale: showAuto,
        builder: (_, context) => IconButton(
          icon: LangIconWithToolTip(
            localeNameFlag: LocaleSwitcher.current,
            multiLangCountries: MultiLangCountries.onlyFlag,
          ),
          onPressed: () => _showLocalePicker(context),
        ),
      );
    } else {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          width: (langs.length + (showAuto ? 1 : 0)) * 50,
          child: LocaleSwitcher.custom(
            showOsLocale: showAuto,
            // numberOfShown: 2,
            builder: (langCodes1, context) {
              final langCodes = SupportedLocaleNames.fromEntries(
                langCodes1.where(
                  (lc) =>
                      langs.contains(lc.language) ||
                      (showAuto && lc.name == systemLocale),
                ),
              );
              if (langCodes.length <= 1) {
                // AnimatedToggleSwitch crash with one value
                langCodes.addShowOtherLocales();
              }

              // if (langCodes.contains(null)) {
              //   debugPrint(langCodes.toString());
              //   return CircularProgressIndicator();
              // }
              var current = LocaleSwitcher.current;
              if (!langCodes.entries.contains(current)) {
                current = langCodes.entries.first;
              }

              return AnimatedToggleSwitch<LocaleName>.rolling(
                values: langCodes,
                borderWidth: 0,
                height: 48 * size,
                indicatorSize: const Size(48 * size, 48 * size),
                fittingMode: FittingMode.none,
                current: current,
                onChanged: (langCode) {
                  if (langCode.name == showOtherLocales) {
                    _showLocalePicker(context);
                  } else {
                    LocaleSwitcher.current = langCode;
                  }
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
              );
            },
            // shape: circleOrSquare? const CircleBorder(eccentricity: 0) : null,
          ),
        ),
      );
    }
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
