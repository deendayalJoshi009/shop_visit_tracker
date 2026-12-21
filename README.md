# Shop Visit Tracker

An offline-first Flutter app for field agents recording shop visits. Visits are saved to SQLite before synchronization, so agents can keep working without a connection and see each visit's sync state.

## What it does

- Log a visit with a required shop name and outcome and an optional note.
- Show today's visits, local summary counts, and connectivity state.
- Retain visits across app restarts and show pending, syncing, synced, or failed status.
- Synchronize eligible visits through a deterministic fake remote API, with manual retry and automatic retry while the app is active.

## Screenshots

Actual screenshots from Android tablet verification (debug build, manually entered test visits):

| Today's visits | Log visit |
| --- | --- |
| ![Today's visits screen](docs/screenshots/todays_visits.png) | ![Log visit screen](docs/screenshots/log_visit.png) |

## Stack and prerequisites

Flutter, Dart, Material 3, Riverpod, sqflite, connectivity_plus, uuid, and intl. Tests use flutter_test and sqflite_common_ffi. The verified environment used Flutter 3.44.8 and Dart 3.12.2. Install a compatible Flutter SDK and Android SDK, then connect an Android device or start an emulator. iOS was not device-tested.

## Run and test

From the project root:

```bash
flutter pub get && flutter run
```

PowerShell 5.1 does not support `&&`; run `flutter pub get` and `flutter run` as separate commands. PowerShell 7 supports the command above. If several devices are connected, use `flutter devices`, then `flutter run -d <device-id>`. VS Code users can use the included Flutter launch configuration.

```bash
flutter analyze
flutter test
flutter build apk --release
```

The release APK is a compilation check; its current Android signing configuration uses the debug key.

## Architecture and data

```text
lib/
  core/database/          Versioned SQLite database
  core/network/           Connectivity adapter
  core/theme/             Material 3 theme
  features/visits/
    domain/               Visit model and repository contract
    data/                 SQLite repository, local source, fake remote API
    application/          Riverpod providers and sync engine
    presentation/         Today's visits and log visit screens
test/                     Widget, persistence, and sync tests
```

The app uses `shop_visit_tracker_v1.db`, keeping its schema separate from any legacy Drift database. The `visits` table holds both visit details and durable sync metadata; there is no separate queue. IDs are UUIDs, enum values are stored as stable strings, and timestamps as UTC epoch milliseconds. Today's screen queries local calendar boundaries and sorts newest first. Duplicate IDs cannot overwrite existing visits. The app does not clear application data or automatically delete unsynced visits.

## Offline synchronization

Saving completes locally first. Eligible visits from any date move from `pending` or `failed` to `syncing`, then to `synced` on success or `failed` on request failure or timeout. Failures retain the original visit details and schedule the next attempt. Interrupted `syncing` records are recovered at startup. Sync requests run sequentially, and repeated triggers share one worker.

Retries use exponential delays of 2, 4, 8, 16, and 32 seconds, capped at 60 seconds. Synchronization is requested on startup, foreground resume, connectivity restoration, new saves, scheduled retry, and manual retry. Connectivity is only a network availability hint; remote requests can still fail. The fake API is an in-process deterministic stub with UUID-based idempotency, configurable failures, and no external network calls. Its remote records disappear when the process restarts. Request timeout is 10 seconds.

In debug builds, use **Debug options → Fail next sync (debug)** on Today's Visits to simulate a temporary remote failure. The control is absent from release builds.

## Manual offline test and recording checklist

1. Show Today's Visits and Log Visit; create a visit while online and observe its sync status.
2. Disable network access and create another visit; confirm it remains visible as pending.
3. Force-stop and reopen the app while still offline. Do not clear app data. Confirm the visit remains.
4. Restore connectivity and observe automatic synchronization without refreshing the screen.
5. In a debug build, set **Fail next sync (debug)**, save a visit, and show the failed state followed by retry recovery.

This is also the suggested short screen recording sequence. No recording is included in this repository.

## Verification

The Phase 4 review completed with 30 passing automated tests, zero analyzer issues, and a successful Android release APK build. The app was exercised on an Android tablet (SM-X706B, Android 16) for online and offline saves, persistence after force-stop, synchronization after reconnecting, and temporary failure with retry recovery. The screenshots above came from that tablet. See the final Phase 5 report for the latest analysis and test results.

## Development and limitations

Codex assisted with implementation, tests, audit, and documentation; changes were reviewed and verified during the phased assignment workflow.

- The remote API is an in-process deterministic stub, and its remote records do not persist across process restarts.
- Synchronization runs only while the application is active. There is no terminated-app background task.
- Connectivity reports network availability, not guaranteed remote reachability.
- The Android release build currently uses debug signing and is not ready for production distribution.
- Optional shop-front photo capture was not implemented.
- iOS has not been verified on a physical device.

With more time, the next steps would be a persistent remote service with server-side idempotency, a migration plan for legacy data if needed, production signing and distribution setup, and broader device accessibility testing.
