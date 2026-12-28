# Sweet Whisk

**Sweet Whisk by Laura** is a local-first mobile app for a small cookie and cake shop. It keeps track of the cookies, cakes and batters you make, what is reserved for which order, what has been delivered, what is still outstanding, and the profit each order and each month actually makes.

It also stores your **recipes** and scales every ingredient for a different yield or round cake size. It runs on **Android and iPhone**, keeps all shop data offline on the phone, supports **English** and **Portuguese (Portugal)**, and can update itself on Android from **GitHub Releases**.

<p>
  <img src="docs/screenshots/orders-en.png" width="190" alt="Orders list">
  <img src="docs/screenshots/order-detail-en.png" width="190" alt="Order detail with partial delivery">
  <img src="docs/screenshots/inventory-en.png" width="190" alt="Inventory">
  <img src="docs/screenshots/reports-en.png" width="190" alt="Monthly report">
</p>

More screenshots — calendar, item detail, totals, settings, onboarding and Portuguese screens — are in [`docs/screenshots`](docs/screenshots).

A dedicated set showing **cookies sold individually** (unit = cookie/cookies, Portuguese unidade/unidades, with English and Portuguese versions and a zipped copy) is in [`docs/screenshots/single-cookies`](docs/screenshots/single-cookies).

---

## What it does

- **Inventory** — create each cookie, cake or batter you make as a stock item with its own unit (dozen, cake, litre, box…) and an optional plural unit (dozens, cakes, litres, boxes…) used automatically for quantities other than one. The app shows **on hand**, **reserved** and **available** quantities, stock value and weighted-average cost. You can allow decimal quantities for things sold by weight or volume.
- **Recipes** — save recipes under **Inventory → Recipes** that make a set number of units (for example 36 cookies) or round cakes at a base diameter. Open a recipe to scale all ingredient amounts for another yield, number of cakes or tin diameter: unit recipes scale linearly, while round cakes scale by pan area at the same height. Yield fields use − / + steppers with direct typing, and show the scaling factor beside the computed amounts. Recipes can be edited or deleted and are included in backups. Ingredient lines are standalone name/quantity/unit entries; recipes do not deduct stock or calculate costs.
- **Open order needs** — on-hand stock is ready or frozen dough that still needs cooking, while reserved stock is cooked and awaiting delivery. The Inventory overview splits each item's undelivered open-order quantity into what is **missing from inventory** (not on hand yet), what is **to cook** from available dough, and what is already **reserved** (cooked but not yet delivered) — for example 2 dozen missing, 3 dozen to cook and 4 dozen reserved. It updates as stock is added, reservations change and deliveries are recorded, and confirms when nothing remains to cook, add or deliver. The card header stays in place while its rows animate closed and reopen.
- **Stock in and corrections** — add stock with a quantity, cost and date, entering the cost either as a batch total or per unit (with a live computed batch total before saving). A count correction fixes counting mistakes without affecting profit. Unused items can be archived and restored; items used by past orders stay in history.
- **Orders** — create an order with a due date, optional customer name, optional phone contact and optional Instagram handle. Each line tracks **ordered**, **reserved**, **delivered** and **remaining** quantities. A **Previous customer** picker on new orders fills only the customer and contact fields.
- **Repeat orders** — start a new order from an old one with the customer/contact/Instagram, active items and previous quantities and prices copied from it. The due date defaults to seven days from today, notes stay empty, no reservations are copied, archived items are left out with a notice, and the old order is untouched. When an item's current default price differs from the copied price, the new form shows it as a hint.
- **Order reminders** — opt-in local reminders for open orders that still have items to deliver: by default at **18:00 the day before** and **08:00 on the due date**, both editable in Settings. Notifications are scheduled on the phone with no account or internet, use inexact battery-friendly alarms (no exact-alarm permission), reschedule after order changes, language or timezone changes, restores and restarts, and tapping one opens that order. Closed, cancelled and fully delivered orders never notify.
- **Shareable order summary** — from any non-cancelled order, preview and share a branded customer-facing summary as a **PDF** or **portrait image** through the system share sheet. It includes the customer/Instagram, items, quantities with singular/plural units, unit prices, line totals, per-line delivery status and total (with delivered so far/remaining for partial open orders). Order notes are off by default, the summary language toggles between English and Portuguese (defaulting to the app language), and stock costs, profit and reservations are never shown.
- **Reservations** — reserve available stock for a line, change the reservation or release it. Reserved stock stays on hand but is no longer available to other orders.
- **Partial deliveries** — record a delivery for any quantity up to the line's own reservation plus stock not reserved by other orders. The remaining quantity updates immediately, so partially fulfilled orders and what is still needed are always visible.
- **Order closure** — close an order when everything is delivered, close it with a remainder (releasing reservations; only delivered items count), or cancel it while it has no deliveries. Open orders can be edited and the last delivery can be undone. Closed and cancelled orders are read-only.
- **Order profit** — every order shows its actual delivered sales and cost, the estimated cost to finish outstanding items, profit so far and projected profit. Closed orders show final figures.
- **Calendar** — a Monday-first monthly calendar placing each order on its due date, with status dots, overdue highlighting and the selected day's orders underneath.
- **Monthly reports** — sales, cost of goods, gross profit, margin and a per-item breakdown. Figures are counted on the day items are **delivered**, not when the order is due. Open orders only count once items are delivered.
- **Languages** — complete English and Portuguese (Portugal) interfaces, switchable individually or following the device language. Dates, numbers and currency follow the locale; prefilled numeric inputs use the locale's decimal separator (`12,50` and `1,5` in Portuguese, `12.50` and `1.5` in English) and both separators are accepted when typing.
- **Contacts and Instagram** — link an order to a phone contact using the system contact picker (saving a local snapshot of name and number) and/or store an Instagram handle that opens the profile externally. No Instagram login, API lookup or scraping is involved.
- **Backup and restore** — create a single versioned JSON backup (format v3) and restore it through the system share sheet and file picker. Restoring validates the file and replaces all data only after confirmation. Existing v1 and v2 backups remain accepted; v1 items gain plural unit labels from their singular labels, and older backups start with an empty recipe book.
- **CSV exports** — orders (one row per order line), inventory and monthly figures, ready for Excel, Numbers or Google Sheets.
- **Android app updates** — Settings → App updates checks the public GitHub releases, shows release notes, downloads the APK with progress and verifies its SHA-256 checksum before opening Android’s installer. An optional daily automatic check shows a dot on the Settings tab when an update is waiting.

All shop data lives in a local SQLite database on the phone. There is no account, backend, analytics or cloud sync. On Android the app contacts only GitHub (`api.github.com` and `github.com`) when you check for or download an update. The iPhone build does not include the updater.

---

## How the numbers work

### Weighted-average stock cost

Stock items and recipes are separate layers: inventory items are the things you stock and sell, while recipes are standalone notes and calculators. Each stock item has one stock pool: quantity on hand and total value on hand.

- Adding stock blends its total cost into the pool. Example: 12 cookies costing €12, followed by 12 costing €24, leaves 24 cookies worth €36 — an average of **€1.50 each**.
- Delivering stock consumes value in proportion to the quantity taken. Selling 12 of those cookies records **€18** cost; the other 12 remain worth €18.
- Consuming the entire pool always consumes its entire value, with rounding remainders kept in the stock pool, so totals reconcile to the cent.
- Changing average cost later never rewrites earlier deliveries; each delivery stores the cost recorded at that moment.
- **Estimate for outstanding items** uses the item's current average cost. If a remaining item has no stock/cost basis, its estimate shows as unavailable until stock is added.

### Order lifecycle

```
Open ──► (record deliveries, can be partial) ──► Close            (all delivered)
  │                                          ├──► Close with remainder (outstanding items cancelled, reservations released)
  └──► Cancel (only before any delivery)     └──► Undo last delivery (while still open)
```

- Only **open** orders can be edited, delivered, reserved, undone, closed or cancelled.
- A line's reservation can never exceed what it still needs, and an item's total reservations can never exceed its stock on hand.
- Fulfilment may use the line's own reservation plus available unreserved stock; other orders' reservations are protected.
- Undoing a delivery puts its quantity and recorded cost back into stock. It does not re-create the reservation that the delivery consumed.
- Editing lines on an order with no deliveries keeps existing reservations for items that stay on the order (capped at the new ordered quantity) and releases reservations for removed items. Once any delivery exists, items and prices are locked; only details such as customer, due date, notes and links can be changed.
- Closing with a remainder or cancelling releases remaining reservations. Undelivered quantities never become sales or cost.

### Stock corrections

- A correction sets the actual on-hand quantity. Stock value is adjusted in proportion to the quantity change at the current average cost, so average cost stays the same.
- Corrections cannot reduce stock below what is reserved for open orders.
- Corrections are recorded in stock history but are **not** part of order cost or monthly profit.

### Recipe scaling

- A **units** recipe stores a base yield and its ingredient lines. For a target yield, every ingredient is multiplied by `target yield ÷ base yield`.
- A **round cake** recipe stores a number of cakes and a base diameter (entered in centimetres with up to one decimal, stored in millimetres). For a target number of cakes and diameter, every ingredient is multiplied by `(target cakes ÷ base cakes) × (target diameter ÷ base diameter)²`. Scaling assumes round tins and the same height.
- Ingredient amounts are calculated from the exact ratio and rounded half-up once to three decimal places when displayed. The saved recipe never changes when the calculator changes.
- Each ingredient line keeps its own free-text unit; there is no ingredient-to-ingredient unit conversion. Recipes are not linked to inventory stock items, so they do not deduct stock, affect order or monthly costs, or calculate recipe cost.

### Monthly profit

- **Sales delivered** = sum of delivered value on fulfilment records dated in the month.
- **Cost of goods** = sum of stock cost recorded on those fulfilment records. If a batch was recorded with zero cost, its deliveries carry zero cost.
- **Gross profit** = sales − cost. **Margin** = profit ÷ sales.
- An order with deliveries in more than one month is split naturally across those months.
- Deliberately outside the app: ingredient stock tracking, automatic stock deduction from recipes, recipe costing, waste logging, rent/labour/overheads, VAT, discounts, delivery fees, payment/deposit tracking, push/cloud notifications and cloud sync. Order reminders are local on-device notifications, not push messages. Prices are entered per order line and treated as flat sales amounts.

---

## Languages

| English | Português (Portugal) |
|---|---|
| <img src="docs/screenshots/orders-en.png" width="190"> | <img src="docs/screenshots/orders-pt.png" width="190"> |
| <img src="docs/screenshots/order-detail-en.png" width="190"> | <img src="docs/screenshots/order-detail-pt.png" width="190"> |
| <img src="docs/screenshots/reports-en.png" width="190"> | <img src="docs/screenshots/reports-pt.png" width="190"> |

Language lives in **Settings → Language** with three choices: follow device, English, or Português (Portugal). The choice is stored in the local database (and included in backups). Product names, units and notes are user-entered data and are not translated.

---

## Design

The visual identity comes from the supplied **Sweet Whisk by Laura** logo:

- **Palette:** cream `#FEF0D6`, deep cocoa `#2C1200`, sage green `#57674D`, warm ivory `#FFFBF2`, with honey and terracotta supporting tones for partial, overdue and negative states. Foreground/background combinations meet WCAG AA contrast; colour is always paired with text or an icon.
- **Typography:** *Fraunces* (display serif) for titles, hero figures and the app name; *DM Sans* for body, controls, tables and numeric values with tabular figures for money. Both fonts are bundled offline as static TTF instances under `assets/fonts` (SIL Open Font License; licence texts included).
- **Motifs:** the logo's double-rule border becomes the frame on key summary cards; the whisk-and-heart emblem appears in empty states and derived launcher/icon assets. Original SVG in `/home/jellyo/Imagens/laura01.svg` was cleaned into `assets/brand/logo.svg`; the simplified launcher icon and splash mark were generated from its whisk and heart.

---

## Tech stack and project layout

- **Flutter 3.50.4 / Dart 3.14.4** (FVM stable), Material 3
- **sqflite** local SQLite database (no ORM)
- **provider** for app state
- **intl** for pt-PT/en date, number and currency formatting
- **flutter_svg** for brand assets
- **http** and **crypto** for GitHub release checks, APK download and SHA-256 verification
- **flutter_local_notifications**, **timezone** and **flutter_timezone** for local order reminders
- **pdf** for the branded order summary PDF (Fraunces, DM Sans and the logo are bundled offline)
- **flutter_contacts**, **url_launcher**, **share_plus**, **file_picker**, **path_provider**, **package_info_plus** for device features

```
lib/
  main.dart, app.dart          app bootstrap, MaterialApp, locale and theme
  core/                        palette, theme, date/money/quantity/unit helpers, recipe scaling, exceptions
  summary/                     customer-facing order summary content and branded PDF builder
  reminders/                   order reminder interface and local notification implementation
  data/
    app_database.dart          schema and migrations (version 3)
    models.dart                immutable domain models and derivations
    shop_repository.dart       transactional stock, recipe, order, report and backup operations
    backup_codec.dart          backup parsing, validation and integrity checks
    csv_exporter.dart          localized CSV builders
  services/device_services.dart  thin boundary around contacts, files, text/binary sharing, links and the APK installer channel
  updates/
    update_service.dart        update model, service interface and unsupported fallback
    github_update_service.dart GitHub release parsing, APK download and checksum verification
  state/app_state.dart         data revision, language, backup/export, order reminders and updater state machine
  l10n/                        English and pt-PT catalogues + Localizations delegate
  ui/
    home_shell.dart            5-tab shell (Orders, Calendar, Inventory, Reports, Settings), self-update badge and launch check
    orders/                    list, detail, form (new/edit/repeat), reserves/deliveries and summary preview
    recipes/                   inventory recipes list, form, detail and live scaling calculator
    inventory/, calendar/, reports/, settings/, widgets/
    settings/updates_section.dart  Android-only updates card
assets/
  brand/                       cleaned logo, derived emblem, launcher/splash sources
  fonts/                       Fraunces and DM Sans + licences
android/, ios/                 native projects, icons, splash, permissions, update installer channel
.github/workflows/             Android release workflow (tag → signed APK + GitHub Release)
test/                          unit, data-integrity, updater, widget tests and test harness
docs/screenshots/              visual reference captures (demo data)
docs/releases/                 release notes embedded in GitHub Releases (shown in the updater)
```

---

## Running the app

Requirements: Flutter 3.50.4 (Dart 3.14+) or FVM. From this workspace:

```bash
fvm flutter pub get
fvm flutter run            # with an Android emulator/device or iPhone connected
```

Or use a global `flutter` on your `PATH`. On first launch the app starts empty: add a stock item in **Inventory**, add stock, then create an order.

No demo data is included in the production app. Demo data used for screenshots lives only under `test/support/demo_seed.dart`.

---

## Tests and checks

```bash
fvm flutter analyze --no-fatal-infos
fvm flutter test
```

`--no-fatal-infos` keeps the Flutter 3.50 `material.dart` deprecation notices informational while still failing on real errors and warnings. The suite covers:

- weighted-average costing, rounding and proportional pool consumption;
- open-order needs for missing, to-cook and reserved cooked stock across deliveries and reservations;
- allocations, reservation guards, partial deliveries, undo, close/close-with-remainder/cancel and edits;
- stock corrections, archiving, fractional units, plural unit labels and restoring archived items;
- locale-aware prefilled numbers (comma/dot) and schema v1 → v2 item migration;
- monthly and per-item reports across month boundaries;
- order reminder rules (open orders with remaining items only, day-before/due-day times, localization, permission denial/rollback, reschedules on mutations/language/restore/resume/restart and tap payloads);
- order summary content, branded PDF generation in both languages and portrait PNG capture, plus repeat-order/previous-customer flows;
- recipe scaling and rounding (unit yields and round-cake pan area), recipe CRUD and validation, and backup round-trip with recipe validation;
- backup round-trip, v1/v2 backup compatibility, reminder setting validation, tampered/inconsistent backup rejection and replace-only restore;
- localized CSV output;
- GitHub release parsing, version comparison, checksum verification, download errors and storage failures;
- updater state: manual checks, daily automatic checks, download/install permission flow, retries and Portuguese/English labels;
- English/Portuguese key and placeholder parity;
- widget flows: onboarding, item creation, language switching, stock sheets, full order lifecycle with totals, undo, backup/restore preview and CSV export buttons, reminder settings and tap navigation, repeat orders, previous customer picker, summary preview/PDF/image sharing, recipe creation/editing/deletion and live scaling with yield steppers, locale prefills, plus a small-phone/larger-text layout pass.

Tests use in-memory SQLite (`sqflite_common_ffi`, no-isolate mode), fake device services for contacts, text/binary sharing, file picking and external links, and a fake order-reminder service.

### On-device smoke test

With an Android emulator or test device connected:

```bash
fvm flutter test integration_test/app_smoke_test.dart -d emulator-5554
```

The integration test runs the app with real SQLite and platform plugins against a temporary database file: it creates a stock item through the UI, checks the Settings updater screen against a static fake update source, verifies the auto-check toggle persists, then reopens the database and confirms the item is still there. It builds and installs a debug APK, so run it on an emulator/test device rather than a phone holding a release-signed install with real data (uninstall or use a different device if Android refuses the signature change). Android's package installer and Play Protect dialogs are outside `integration_test` and remain part of the manual release smoke check. The same test runs on request from GitHub Actions via `gh workflow run android-integration.yml`.

---

## Building for Android

The project uses Gradle wrapper 9.5.0, Android Gradle Plugin 9.3.1 and Kotlin 2.4.20 (the Flutter 3.50 Android toolchain), compiles against Android SDK 37 with core library desugaring as required by `flutter_local_notifications`, and requires **JDK 17–24**. On this machine Android Studio's bundled JBR is JDK 25; the build is verified with the installed JDK 21:

```bash
fvm flutter config --jdk-dir=/usr/lib/jvm/java-21-openjdk
fvm flutter build apk --release
```

Release builds require `android/key.properties` pointing at the Sweet Whisk release keystore; without it the Gradle configuration fails with a signing message. The keystore and passwords live outside the repository (currently `~/.config/sweet-whisk/keys/sweet-whisk-release.jks` and `credentials.txt`, both readable only by your user). **Back those files up privately.** Losing the keystore means existing installs cannot be updated and would have to be uninstalled and reinstalled from a backup.

The release manifest declares:

- `READ_CONTACTS` — optionally attach a phone number from the system contact picker; if declined, the picker falls back to name only.
- `INTERNET` — check `api.github.com` and download release APKs from `github.com`.
- `REQUEST_INSTALL_PACKAGES` — hand a verified update to Android's package installer. Distribution through GitHub Releases is a sideload flow; Google Play restricts this permission, so a Play Store release would need a different update mechanism.
- `POST_NOTIFICATIONS` — ask Android 13+ for notification permission when order reminders are switched on.
- `RECEIVE_BOOT_COMPLETED` — lets scheduled order reminders be restored after a reboot. The app does **not** request `SCHEDULE_EXACT_ALARM` or `USE_EXACT_ALARM`; reminders use inexact alarms.

The app icon and native splash were generated with `flutter_launcher_icons`; the native splash assets are checked in and no runtime splash plugin is needed.

### Releases and GitHub Actions

Pushing a tag such as `v1.2.0` runs [`android-release.yml`](.github/workflows/android-release.yml):

1. checks the tag matches `version:` in `pubspec.yaml` (for example `1.2.0+4` ↔ `v1.2.0`);
2. installs JDK 21 and Flutter 3.50.4, runs `flutter analyze --no-fatal-infos` and `flutter test`;
3. writes the release keystore and `android/key.properties` from four repository secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`;
4. builds a universal signed release APK and publishes a GitHub Release with:
   - `SweetWhisk-android.apk`
   - `SweetWhisk-android.apk.sha256`
   - release notes from `docs/releases/<tag>.md` when that file exists.

Tags containing `-` (for example `v1.2.0-beta.1`) are published as pre-releases and are ignored by the in-app updater, which reads `/releases/latest`.

To cut a release:

```bash
# bump the version name and build number in pubspec.yaml, add release notes
git tag v1.2.0
git push origin v1.2.0
gh run watch
```

### How the in-app updater works

- The app checks `https://api.github.com/repos/JellyO1/sweet-whisk/releases/latest` (override at build time with `--dart-define=UPDATE_REPO=owner/repo`). No token or account is needed.
- A newer `vMAJOR.MINOR.PATCH` tag shows the release notes and download size. The APK is streamed to the temporary `updates/` directory; SHA-256 is verified against the `.sha256` asset before the installer is launched.
- Android verifies the APK signature at install time: releases not signed with the same release key are rejected. Keep using the same keystore.
- If “Install unknown apps” is not allowed yet, the app opens that system setting and refreshes its state when you return.
- Up-front data is untouched by an app update; the SQLite database is preserved and future schema changes must use `AppDatabase._migrate`.
- First install of a release-key-signed build cannot replace an older debug-signed build. Back up, uninstall, install, restore — afterwards, in-app updates work.

### 1.0.0 → 1.1.0 signing transition

Older APKs (including `SweetWhisk-1.0.0.apk`) were signed with the debug key. Install `v1.1.0` once manually (Settings → Create backup first if the phone has real data), then restore the backup.

## Building for iPhone

The iOS project is configured (deployment target **iOS 14.0**, bundle display name **Sweet Whisk**, `CFBundleLocalizations` for `en` and `pt-PT`, `NSContactsUsageDescription`, and a `Podfile`) and the Dart code has no Android-only dependencies.

An actual iPhone build and signing were **not** produced here because this workspace is Linux. On a Mac with Xcode and an Apple ID/Developer account:

```bash
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace     # set your team/bundle identifier, then run
# or, for TestFlight / App Store:
flutter build ipa
```

Real-device checks to do on iPhone: contact picker, share sheet for backup/CSV/order summary PDF and image, external Instagram/phone links, and enabling order reminders (notification permission prompt, background delivery and tap-to-open). These are wrapped through `DeviceServices` and the reminder service interface, so behavior is consistent with Android, but plugin behavior should be verified on hardware.

---

## Backup format

Backup files are readable JSON:

```json
{
  "format": "sweet-whisk-backup",
  "schemaVersion": 3,
  "exportedAt": "2026-12-21T10:30:00.000Z",
  "data": {
    "items": [],
    "recipes": [],
    "recipe_ingredients": [],
    "stock_additions": [],
    "stock_adjustments": [],
    "orders": [],
    "order_lines": [],
    "fulfillments": [],
    "settings": []
  }
}
```

Files are named `sweet-whisk-backup-YYYY-MM-DD.json`. Format v3 adds `recipes` and `recipe_ingredients`. Format v2 added `unit_label_plural` to items and order reminder settings (`order_reminders_enabled`, `order_reminders_day_before_minutes`, `order_reminders_due_day_minutes`). Version 1 and 2 backups are still accepted: v1 items are given a plural label equal to the singular one, and older backups start with no recipes. Restore checks the envelope, columns, types, foreign keys, recipe scaling rules, reminder setting ranges and business invariants (for example that stock quantity equals additions plus corrections minus deliveries, that values reconcile, that fulfilled quantities match delivery records, and that every recipe has at least one valid ingredient line) **before** changing anything. Restore replaces all tables transactionally, cancels stale scheduled reminders and reschedules them for the restored data, and updates the in-app language if the backup contains a language preference.

Backups are **not encrypted** and include customer contact snapshots/Instagram handles; keep them somewhere safe. CSV files are for spreadsheets only and cannot be restored.

## CSV exports

| Export | Rows | Contents |
|---|---|---|
| Orders | one per order line | order #, order status, delivery state, due date, customer, contact name/phone, Instagram, item, unit, ordered/reserved/delivered/unfulfilled quantities, unit price, delivered value, delivered cost, delivered profit |
| Inventory | one per item (including archived) | category, unit, on hand, reserved, available, average unit cost, stock value, default price, archived flag |
| Monthly figures | one per month with deliveries | sales, cost of goods, gross profit, margin % |

All CSVs use UTF-8 with BOM (for Excel), CRLF line endings, RFC 4180 quoting, ISO dates (`YYYY-MM-DD`), dot decimal numbers and headers in the currently active language.

---

## Known limits and next steps

- **One phone is the source of truth.** There is no live sync between devices; moving to a new phone is backup + restore. The backup file can be used to replace another phone's data, not merge two phones.
- **iPhone packaging is deferred** as agreed; see the build notes above. The in-app updater is Android-only and hidden on iPhone.
- **In-app updates use GitHub Releases on Android only.** Release checks require an internet connection; tag pushes publish immediately after CI passes. Pre-release tags are ignored by the stable updater channel.
- The application ID remains `com.sweetwhisk.sweet_whisk`; changing it would break the Android update path.
- Real-device testing is still recommended for the contact picker permission flow, notification permission/delivery and share sheet/file picker on both platforms.
- Order reminders are local to each phone and intentionally inexact (battery-friendly), so delivery can drift slightly; they are not push notifications and do not sync between devices.
- Recipes are a standalone book and calculator: ingredients are not linked to Inventory stock items, are not deducted when baking, and do not feed recipe cost or order profit. Cake scaling supports round tins at the same height; there is no unit conversion between ingredient lines.
- Not in the app by design: waste/overhead accounting, VAT, payments/deposits, discounts/fees, automatic scheduled backups, push/cloud notifications and photo attachments.
