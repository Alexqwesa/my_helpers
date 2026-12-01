# Shared helper improvement plan

The findings below describe commit `f58948d`. Fix translation error logging first. A failed lookup can write a record and its exception to the console even when the consuming app disables diagnostics. The next changes address observable behavior in the public table, date, translation, and upload helpers. Each numbered item can ship independently.

All five fixes are implemented. The commits in plan order are `38a514b`, `9c8d8d9`, `ddda0b6`, `ca8fcd4`, and `481c911`.

## 1. Keep translation records out of error logs

Four catch blocks print the input object, raw exception, and stack. A test with a throwing translation getter confirmed that both the record text and exception text reached `debugPrint` with `AppDiagnostics` disabled. [Translation error handlers](packages/my_helpers_flutter/lib/features/l10n/get_translations.dart)

Keep missing translations on their existing fallback paths. For unexpected exceptions worth recording, use the shared `AppDiagnostics.recordException` with a stable event identifier. Report the exception once per lookup. [Diagnostics contract](README.md#diagnostics-with-talker)

**Acceptance test.** Use a record and exception containing distinct marker strings. Exercise the public lookup with diagnostics enabled and disabled. Capture console output and exported history, check that both markers are absent, and verify the caller still receives the expected fallback.

## 2. Restore the documented AppTable header behavior

With the caller applying each sort request, three taps on an initially unsorted header produced ascending, descending, descending. Pluto cycles to its unsorted state on the third tap, which the adapter converts to `ascending: false`. A second issue affects columns with a custom `header`. The visible header shows the title, but the underlying `PlutoColumn.title` is empty, leaving its selector entry blank. The existing sort test invokes the callback directly and misses the tap sequence. [Sort callback](packages/my_helpers_flutter/lib/features/meta_pluto_grid/app_table.dart) · [Column title](packages/my_helpers_flutter/lib/features/meta_pluto_grid/app_table.dart) · [Current test](packages/my_helpers_flutter/test/app_table_test.dart)

Translate Pluto's third title-tap state into an ascending request. Preserve any explicitly requested sort direction and keep sorting in the caller. Always set the data column's plain title, including when a widget renders its header. [AppTable integration rules](packages/my_helpers_flutter/lib/features/meta_pluto_grid/README.md#apptable-integration)

**Acceptance test.** Tap the actual header three times and expect ascending, descending, ascending. Verify the supplied row order survives each tap. Open the column selector and find the custom column by its readable name.

## 3. Make ConstDateTime safe to use as a map key

For the same local instant, a native `DateTime` compared equal to a `ConstDateTime`, while reversing the operands returned false. A map keyed by the wrapper also missed a lookup using the native value. The wrapper delegates chronological comparisons but inherits identity equality and hashing. This affects callers using the exported `nullDate` sentinel. [ConstDateTime](packages/my_helpers_dart/lib/features/const_date_time.dart) · [Sentinel declaration](packages/my_helpers_dart/lib/features/constants.dart)

Implement value equality and hashing consistent with the wrapped local `DateTime`. Keep the const constructor and the existing distinction between local and UTC dates. Add a package-local Dart test suite for this contract.

**Acceptance test.** Check both operand orders, equal hashes, and map and set lookups with either representation inserted first. Include separately constructed wrappers, different instants, and a UTC value for the same instant.

## 4. Apply the same translation fallback order to lists and maps

When Vietnamese was requested and only Russian and English names existed, `getName` returned Russian for a Russian-first list and English for an equivalent keyed map. For lists, `getTranslation` returns the first entry on a miss. The name helper then stops before trying its English fallback. [Iterable lookup](packages/my_helpers_flutter/lib/features/l10n/get_translations.dart) · [Name fallback loop](packages/my_helpers_flutter/lib/features/l10n/get_translations.dart)

Use the existing exact-match helper while walking preferred languages for names, short names, and descriptions. Preserve the public `getTranslation` first-entry fallback for direct callers, and retain the documented field and direct-object fallbacks. [Exact lookup](packages/my_helpers_flutter/lib/features/l10n/get_translations.dart)

**Acceptance test.** Run the same cases against a keyed map and both list orders. Cover a present requested language, a missing language, a missing field, and a configured multilingual order. Require the same displayed text for equivalent inputs.

## 5. Stop reading oversized picker streams at the configured limit

The picker path appends every stream chunk to a `BytesBuilder`. When file metadata understates the size, the actual-length check rejects the file only after the entire stream is in memory. The existing underreported-size test supplies bytes that are already allocated. [Stream reader](packages/my_helpers_flutter/lib/features/drag_and_drop_upload_area.dart) · [Existing size test](packages/my_helpers_flutter/test/drag_and_drop_upload_area_test.dart)

When `maxFileSize` is set, check the cumulative length before appending each chunk. Stop the subscription at the first excess, report the existing `tooLarge` result once, and continue with the next queued file.

**Acceptance test.** Use a small stream with deliberately low size metadata and track cancellation. Verify the reader stops at the first over-limit chunk, skips its upload, and uploads the next valid file. A stream exactly at the limit should succeed.

## Package checks and review baseline

At commit `f58948d`, a clean copy resolved with Flutter 3.50.0 and Dart 3.14.0 passed all 81 Flutter helper tests. Running tests at the repository root exercised only the demo counter test, which also passed. Flutter package analysis reported 22 informational findings, including 20 Material import deprecations. Dart package analysis reported one interpolation lint. Dependency resolution updated four entries in the temporary lockfile.

For each change, run its regression test first and then the package checks below. A repository CI job should run the package commands explicitly so the demo smoke test cannot stand in for shared-helper coverage. Handle the Material import migration separately after checking compatibility with the declared Flutter 3.38 minimum. [Workspace guidance](AGENTS.md#development-and-validation) · [Flutter SDK constraint](packages/my_helpers_flutter/pubspec.yaml)

| Working directory | Commands |
| --- | --- |
| Repository root | `flutter pub get` |
| `packages/my_helpers_dart` | `dart analyze` and `dart test` |
| `packages/my_helpers_flutter` | `flutter analyze` and `flutter test` |

The [package workflow](.github/workflows/package-checks.yml) runs both suites on Flutter 3.50.0. Analyzer warnings and errors fail CI. Informational diagnostics remain visible. Keep the SDK Material imports while supporting Flutter 3.38. The stable `material_ui` 1.x releases require Flutter 3.44 or newer.
