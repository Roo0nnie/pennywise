# Penny Wise (PW) — Lean PRD

Source: *Terms of Reference: Penny Wise (PW)* (Annex A defaults adopted as confirmed). Stack: Flutter (Dart) · Android 8.0/API 26+ · Riverpod · Drift + SQLCipher (SQLite) · Android Keystore (flutter_secure_storage) · local_auth · flutter_local_notifications · WorkManager · pdf / excel / share_plus / Storage Access Framework.

## Problem
People track money in notebooks, spreadsheets, and memory. Records are incomplete, budgets are never checked against actuals, savings progress is unknown, and bills are missed. Existing apps need connectivity, force accounts, or hold data on third-party servers.

## Goal
A fully offline, no-login Android app (`com.ronnie.pennywise`) where a user enters a username and starts. They record income, expenses, and transfers in seconds, set budgets and savings goals, automate recurring bills, see on-device insights, and export read-only copies. All data stays on the device, encrypted.

## Primary users
One role: **Primary User** (the username owner). There is one profile per installation and no admin, viewer, or login.

## Non-goals (v1)
- Any online feature: sync, cloud, accounts, ads, analytics, crash reporting, exchange rates. No INTERNET permission.
- Backup, restore, phone-to-phone transfer, or any import (including CSV). Export is one-way and read-only.
- Login, passwords, auth server, multiple profiles, admin console, Viewer Mode.
- Receipt photos, multi-currency (PHP only), languages other than English (strings externalized only).
- Bank/e-wallet linking, real payments, investing, tax, credit scoring, iOS/web/desktop.
- UX/UI design, clickable prototype, and project schedule are pre-ticket deliverables (TOR §X). Tickets assume designs exist.

## Key constraints
- **Offline always.** No function needs a network. No INTERNET permission, Auto Backup disabled, no third-party data-collecting SDKs.
- **Encrypted at rest.** SQLCipher AES-256, key in Android Keystore.
- **Atomic.** Every mutation and its audit entry commit in one DB transaction. A transaction is persisted before success is shown.
- **Single writer per table.** Each table has one owning service. Other epics call it and never write the table directly (see DOMAIN-MODEL cross-epic ownership).
- **Integer money.** Centavos as integers, PHP only, no floats.
- **Additive migrations.** Schema is versioned and upgrades never destroy data.
- **Privacy in logs.** No financial data or username in system logs. Synthetic test data only.
- **Platform code behind interfaces** so an iOS port stays feasible.

## Non-functional requirements
| Area | Target |
|---|---|
| Cold start | ≤ 3 s on a mid-range device (4 GB RAM) |
| Transaction save | ≤ 300 ms |
| Search / filter | ≤ 1 s at 50,000 transactions |
| Dashboard render | ≤ 2 s at 50,000 transactions |
| Scale | ≥ 50,000 transactions; warn at 500 MB DB size |
| Reliability | No data loss on crash/kill; integrity check on launch |
| Time | Device local time zone; instants stored as UTC epoch ms; due dates are date-only |
| Accessibility | Dynamic font scaling, TalkBack; English only, strings externalized |
| Compliance | RA 10173 (Data Privacy Act); privacy policy says nothing is collected; license + vulnerability scan at release |
| Audit retention | Kept ≥ 1 year, or until the user erases all data |

## Definition of Ready
A ticket may start when it has Given/When/Then acceptance criteria, its dependencies are done, and any risky flow it touches (named in its technical notes) is understood.

## Definition of Done
Code + tests merged · acceptance criteria pass · audit checks verified (every mutation writes an audit entry in the same transaction) · PR reviewed · docs updated. There are no permission checks, since there is a single role. No financial data or username appears in logs. Strings are externalized.

## Decisions made
**Gate result:** no questions were asked. The TOR settles every business-fact point: single user/device, no login, no divisions or tenants, no data migration (no import), local notifications only, Annex B empty.

| # | Decision | Rationale |
|---|---|---|
| 1 | **RBAC = one role, no permission keys.** TOR §VI defines only Primary User, so there are no `module.submodule.action` checks. Actors are phrased "As the primary user". | A single-role, no-login app has nothing to enforce. A second role needs a TOR revision, and the key convention is reserved in DOMAIN-MODEL. |
| 2 | **Audit log is in scope**, written in the same DB transaction as the change, append-only via DB triggers, never pruned in v1. | Satisfies TOR §5.11 and the ≥1-year retention; pruning adds risk for no benefit. |
| 3 | **Riverpod** for state, layered architecture (presentation / application / domain / data), **Drift + SQLCipher** for storage. | TOR §VII allows BLoC or Riverpod; Drift gives typed queries, migrations, and reactive streams. |
| 4 | **Money = integer centavos**; account balance is **derived** (opening + Σin − Σout), never stored. | Avoids float error and balance drift. |
| 5 | **Transfers = two linked rows** (`transfer_group_id`). Reconciliation creates an `adjustment` row. Neither counts as income or expense. | Matches §5.2; keeps reports and budgets correct. |
| 6 | **Goals:** a goal linked to a savings account posts a transfer pair from a user-chosen source account (and back on withdrawal). An unlinked goal is a ledger only. | Resolves "reflected in the linked account balance" without double counting. |
| 7 | **Budgets are per-period rows.** Copying a period creates the new rows, and rollover is snapshotted at that moment. Transfers and adjustments are excluded, and splits count under their split categories. | Simple, deterministic, and keeps history stable when settings change. |
| 8 | **Recurring** is idempotent via a unique `(schedule_id, due_date)`. It runs on launch plus WorkManager. Reminders are derived from schedules and re-registered on launch and after reboot. | Safe under concurrent runs. |
| 9 | **PeriodResolver** is the single source of "current period" (month start day, first day of week). | Prevents each epic re-implementing period logic. |
| 10 | **Integrity check** = `PRAGMA cipher_integrity_check` + `integrity_check` on launch. **Erase** = delete DB file + Keystore key + settings, cancel jobs/notifications. | No backup exists, so reset is the only recovery. |
| 11 | Hard-delete user records but keep old/new values in the audit entry. | Audit remains the history. |
| 12 | Lockout timing: 30 s after 5 failed PINs, doubling per further 5, capped at 5 min, persisted across restarts. The DB key lives in Keystore, not behind the PIN, so background WorkManager runs work while locked. | TOR gave only "cooldown". |
| 13 | Category hierarchy is one level (category → subcategory). | TOR says "subcategories"; one level meets it without tree-handling complexity. |
| 14 | All Annex A `[ASSUMED]` values adopted as defaults. RL-7 does the final verification sweep. | Annex B says none are blocking. |
