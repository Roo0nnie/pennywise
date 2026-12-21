# Penny Wise architecture

Penny Wise is a fully offline Android app built with Flutter. There is no server, no login and no network permission.

## Layers

All code is in `apps/mobile/lib`. Dependencies point inward only.

| Folder | Holds |
|---|---|
| `domain` | Pure Dart: `Money` (integer centavos), formats, period and recurrence math, goal maths. No Flutter, no database. |
| `data` | The Drift database (`database.dart`), the encrypted file store (`database_store.dart`), the app logger. |
| `application` | Services, one owner per table, and Riverpod providers. Reports and exporters are in `application/reports`. |
| `platform` | Android-specific code behind interfaces: notifications, WorkManager, file saving and sharing. |
| `presentation` | Screens and widgets. Strings come from `lib/l10n/app_en.arb`. |

The folders `core`, `features`, `services` and `shared` under `lib` are left over from the template this project started from. They no longer compile and are not part of the app.

## Rules that keep the data safe

1. **Encrypted storage.** The database is SQLite built with SQLCipher (AES-256). The key is 32 random bytes kept in the Android Keystore through `flutter_secure_storage`. The app refuses to open a database if SQLCipher is missing.
2. **One write path.** Every change goes through `AppDatabase.runMutation`. It writes the domain rows and an audit entry in one transaction. If anything throws, nothing is saved.
3. **Append-only audit log.** Database triggers abort any `UPDATE` or `DELETE` on `audit_log`. Secrets (PIN, hash, key) are masked before they are written.
4. **One owner per table.** Only `TransactionService` writes `txn`, `txn_split`, `tag` and `txn_tag`. Other features call it.
5. **Integer money.** Amounts are centavos as integers. Account balances are always calculated, never stored.
6. **Additive migrations.** The schema version only grows. Each step adds tables or columns and never drops or rewrites data. A migration runs inside one transaction, and CI tests the upgrade from every earlier version. See `docs/DATA-DICTIONARY.md`.
7. **Checked on launch.** `PRAGMA cipher_integrity_check` and `integrity_check` run at start. A damaged file gets a plain message and a reset option, because there is no backup to restore.
8. **No data in logs.** The only logger refuses personal and financial fields. A test fails if app code prints.

## How things start

`main.dart` opens the store, wires the Android notification service and the WorkManager job, then runs the app. `app.dart` waits for the database, checks the app lock, then shows onboarding or the main tabs.

The recurring-transaction generator runs on launch, on resume and from a daily WorkManager job. A unique index on `(recurring_schedule_id, recurring_due_date)` makes it safe if two runs overlap.

## Android integration

| Need | Used |
|---|---|
| Key storage | Android Keystore via `flutter_secure_storage` |
| Fingerprint and face | BiometricPrompt via `local_auth` |
| Hide amounts in recents, block screenshots | `FLAG_SECURE`, through a small native channel |
| Notifications | `flutter_local_notifications`, inexact scheduling |
| Background work | WorkManager via `workmanager` |
| Saving and sharing exports | The system file picker and share sheet |

## Tests and CI

`apps/mobile/test/pw` holds all tests. The CI job `Mobile` checks generated code, the data dictionary, formatting, analysis and tests, and keeps the test results. `test/pw/release_checks_test.dart` guards the privacy promises.

## Known limits

- Only Android is built. Platform code sits behind interfaces so an iOS port stays possible.
- English only, with every string in the ARB file.
- Pesos only.
