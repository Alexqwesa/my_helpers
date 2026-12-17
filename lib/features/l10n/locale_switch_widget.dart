import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:locale_switcher/locale_switcher.dart';
import 'package:my_helpers_flutter/features/l10n/locale_switch_widget.dart'
    as shared;

export 'package:my_helpers_flutter/features/l10n/locale_switch_widget.dart'
    show LangsForSwitcher, langsForSwitcherProvider;

/// Keeps the original icon picker for compact layouts and single languages.
class LocaleSwitchWidget extends ConsumerWidget {
  const LocaleSwitchWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final languages = ref.watch(shared.langsForSwitcherProvider);
    if (MediaQuery.sizeOf(context).width < 600 || languages.length <= 1) {
      return const LocaleSwitcher.iconButton(
        multiLangCountries: MultiLangCountries.onlyFlag,
      );
    }
    return const shared.LocaleSwitchWidget();
  }
}
