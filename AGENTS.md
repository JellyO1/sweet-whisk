# AGENTS.md

Sweet Whisk is a local-first Flutter bakery stock/order app (English + pt-PT, SQLite, no backend).
`README.md` has the detailed business rules (weighted-average costing, order lifecycle, backup format, CSV, native builds).

## Commands

- Use FVM: `.fvmrc` pins `stable`, and `flutter` is not guaranteed on `PATH`.
  - `fvm flutter pub get`
  - `fvm flutter run`
  - `fvm flutter test`
  - Focused: `fvm flutter test test/repository_test.dart`, or `fvm flutter test test/app_widget_test.dart --plain-name 'inventory overview'`
- `fvm flutter analyze --no-fatal-infos` — plain `analyze` currently exits 1 only on repo-wide `deprecated_member_use` infos from Flutter 3.50's `package:flutter/material.dart`; this flag still catches real errors/warnings.
- Screenshot set: `fvm flutter test tool/screenshot_single_cookies_test.dart --update-goldens` regenerates `docs/screenshots/single-cookies/`.
- Device smoke: `fvm flutter test integration_test/app_smoke_test.dart -d <android-device-id>` (debug APK; can't install over the release-signed build; manual CI run via `gh workflow run android-integration.yml`).
- Format only files you changed. Running `dart format lib test` with the current Dart formatter rewrites many untouched files.
- Android release builds require JDK 17–24 (JDK 21 is documented in README; JDK 25 breaks the Gradle wrapper).

## Architecture and invariants

- Entry flow: `lib/main.dart` → `lib/app.dart` → `lib/ui/home_shell.dart` (5 tabs: Orders, Calendar, Inventory, Reports, Settings).
- All persistence goes through `ShopRepository` (`lib/data/shop_repository.dart`); UI/widgets must not query SQLite directly. Mutations are transactional and guarded by repository rules plus SQLite checks/triggers in `lib/data/app_database.dart`.
- Screens load with a `FutureBuilder` cached by `AppState.revision` and rebuild when that revision changes. After UI mutations use `AppState.run(...)`; tests/fixtures using the repository directly call `state.bump()`.
- Device plugins (`flutter_contacts`, `share_plus`, `file_picker`, `url_launcher`, …) are wrapped in `DeviceServices` (`lib/services/device_services.dart`) so tests can fake them; add new device calls there, not directly in widgets.
- Quantities are integer `*_milli` values (1000 = one unit); money is integer cents. Date-only fields use helpers in `core/dates.dart`.
- Domain semantics: stock on hand is ready/frozen cookie dough that still needs cooking; reserved means cooked but not yet delivered (delivery consumes stock). `StockNeed` / `listStockNeeds()` / the Inventory `Open order needs` card partition open-order demand into Missing, To cook, and Reserved — keep those meanings and tests aligned.
- In-app updates are Android-only: `GithubUpdateService` reads the public GitHub release (assets `SweetWhisk-android.apk` and `.sha256`), `AppState` owns the update state machine, `UpdatesSection` is the Settings UI, and the installer goes through `DeviceServices` → `MainActivity` MethodChannel `com.sweetwhisk.sweet_whisk/updater`. Tests use `FakeUpdateService` / `FakeDeviceServices`.
- Releases: pushing a `vX.Y.Z` tag runs `.github/workflows/android-release.yml`; tag must match `pubspec.yaml` version name. Signing uses `android/key.properties` locally or the four `ANDROID_*` Actions secrets. Never commit keystores, `key.properties`, APKs or `sweet-whisk-backup-*.json`.
- `integration_test/app_smoke_test.dart` uses real sqflite/package_info/updater channel with a temporary DB and a static fake `UpdateService`; it intentionally stops before native installer/Play Protect dialogs (Patrol or adb/UIAutomator would be needed to automate those).


## Localization and UI

- Localization is hand-written maps: `lib/l10n/strings_en.dart` and `strings_pt.dart` (pt-PT). Keys and `{placeholders}` must match exactly; `test/core_test.dart` enforces parity. Add every string to both.
- Use `AppLocalizations` (`l10n.tr` / `l10n.trn`) and existing shared widgets/helpers (`PageWidth`, `AppCard`/`OrnamentedCard`, `StatusChip`, theme/fonts in `core/`) to keep the branded Material 3 look.
- Widget tests run at 390×844 and include a 360×780 / textScale 1.2 overflow pass; keep layouts flexible on small phones.
- Demo data (`test/support/demo_seed.dart`, `single_cookie_seed.dart`) is test/screenshot-only; production starts empty.

## Storage, backup and tests

- SQLite schema is version 1; migrations belong in `AppDatabase._migrate`. The column order in `AppDatabase.tableColumns` is shared with backup export/import — changing schema requires updating `BackupCodec` validation and backup/restore tests.
- Backups are versioned JSON (`sweet-whisk-backup`, `schemaVersion: 1`) validated fully before a transactional replace; CSV exports are separate and not restorable.
- Test harness (`test/support/test_harness.dart`) uses in-memory SQLite via `sqflite_common_ffi` (`databaseFactoryFfiNoIsolate`, `singleInstance: false`), fake device services, loaded app fonts, and a fixed clock defaulting to 2026-12-21 10:30. Use `createHarness(...)` / `pumpApp(tester, h)`; call `setUpTestEnvironment()` in `setUpAll`.
