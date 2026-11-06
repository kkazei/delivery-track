# DeliveryTrack

A personal, offline-first Android app for recording deliveries. It stores each
**delivery amount** and **delivery fee** as separate values and calculates the
totals from them. Records stay in a local SQLite database on the phone. There
is no account, server, or cloud, and you don't need internet.

## Features

| Area | What it does |
| --- | --- |
| Dashboard | Totals for today, this month and all time (amount, fees, total collected), plus recent deliveries |
| Add / edit | Location (suggests places you've used before), amount, fee, notes, and a live total. The date is captured once when you save, and editing never changes it |
| History | Every delivery grouped by day with day totals. You can filter by month and search by location or notes. Tap a delivery to edit it; long-press to delete it |
| Reports | Today, this month, any month, a date range, or all time, with a daily breakdown. Exports to **Excel, PDF and CSV**, each ending in summary totals |
| Backup | A JSON backup after every add, edit or delete; a dated daily backup (WorkManager, best effort, plus a catch-up when the app opens); manual backups; and an optional copy to a folder you choose |
| Restore | From a backup on the phone or from any backup file. Each file is checked before restoring (format, every record, record count, amount and fee checksums), and a safety backup of the current data is made first |
| Themes | System, light or dark. Your choice is remembered |

Money is stored as integer centavos (₱500.00 = `50000`), so there are no
floating-point rounding errors. The combined total is never stored.

## Project layout

```
lib/
  main.dart                     app start, theme, bottom-nav shell, backup scheduling
  app_scope.dart                gives screens access to the services
  models/                       Delivery, DeliveryTotals, ReportPeriod
  database/                     SQLite open/schema + DeliveryRepository (CRUD, totals)
  screens/                      dashboard, add/edit, history, reports, settings
  services/                     backup, export (xlsx/pdf/csv), theme
  widgets/                      summary card, delivery card, bottom navigation
  utils/                        peso formatting/parsing, date formatting
test/                           unit + widget tests
```

## First-time setup (Windows)

1. Install the Flutter SDK (stable) and add `flutter\bin` to `PATH`.
   Android Studio and the Android SDK are already on this machine.
2. Check the setup and accept the Android licences:
   ```
   flutter doctor -v
   flutter doctor --android-licenses
   ```
3. From this folder, generate the Android platform files. This doesn't
   overwrite the existing `lib/`, `test/` or `pubspec.yaml`:
   ```
   flutter create --org com.personal.deliverytrack --project-name delivery_track --platforms android .
   ```
4. In `android/app/src/main/AndroidManifest.xml`, set the app name shown on the
   phone:
   ```xml
   android:label="DeliveryTrack"
   ```
5. Fetch the packages:
   ```
   flutter pub get
   ```
   If a package version can't be resolved against your Flutter version, run
   `flutter pub upgrade --major-versions`, then re-run `flutter analyze`.
   Keep the resulting `pubspec.lock` in git.

## Run, test and build

```
flutter analyze
flutter test
flutter run                 # on a connected phone or emulator
```

### Release signing (once)

Create a signing key. **Keep the `.jks` file and its passwords safe and out of
git.** Future updates must be signed with the same key, or they won't install
over the existing app.

```
keytool -genkey -v -keystore %USERPROFILE%\deliverytrack-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias deliverytrack
```

Create `android/key.properties` (git-ignored):

```
storePassword=<password>
keyPassword=<password>
keyAlias=deliverytrack
storeFile=C:/Users/<you>/deliverytrack-release.jks
```

In `android/app/build.gradle.kts`, load it and use it for release builds:

```kotlin
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) load(FileInputStream(file))
}

android {
    // ...existing config...
    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}
```

### Build the APK

```
flutter clean
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
(`flutter build apk --split-per-abi` gives smaller per-architecture APKs.)

## Backups: where they go

* **Private app storage** (`<app documents>/backups`): `DeliveryTrack_latest.json`,
  the 30 most recent `DeliveryTrack_daily_*.json`, the 20 most recent manual
  backups, and the 10 most recent "before restore" safety copies.
  Uninstalling the app **deletes these**.
* **Backup copy folder** (Settings): pick something like
  `Documents/DeliveryTrack`. Every backup is also written there, so it
  survives uninstalling the app. If Android blocks writing to that folder,
  Settings shows the error. If that happens, pick the folder again or choose a
  different one.
* **Share backup file** (Settings): sends a fresh backup to Drive, email or
  another phone. To move to a new phone, install the app and use
  **Restore from file**.

The daily backup uses Android WorkManager. Android may delay it to save
battery, so the app also creates the day's backup when it opens if it's
missing.

## Manual test checklist

| Test | Expected result |
| --- | --- |
| Add delivery | Record is saved, and the dashboard updates immediately |
| Calculate total | Amount + fee |
| Add multiple deliveries | Grand total updates |
| Change the phone's calendar date | Old records keep their original dates |
| Close and reopen the app | Records remain |
| Turn off Wi-Fi / mobile data | Every feature works |
| Edit delivery | All summaries update, and the date doesn't change |
| Delete delivery | Totals update |
| Export Excel / PDF / CSV | Files open correctly and end with summary totals |
| Automatic backup | "Latest successful backup" time updates after each change |
| Restore backup | Previous records return, and a safety backup is created |
| Switch themes | Appearance changes and is remembered after restart |
