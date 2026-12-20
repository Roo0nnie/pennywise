# Penny Wise — TICKETS

Stack: Flutter (Dart) · Android API 26+ · Riverpod · Drift + SQLCipher · Android Keystore · fully offline. Names, tables, and lifecycles come from `DOMAIN-MODEL.md`; constraints from `PRD.md`. Single role (Primary User), so there are no permission keys. "As standard" under Definition of done means: code + tests merged · acceptance criteria pass · audit checks verified · PR reviewed · docs updated.

## 1. Epic map

| Epic key | Label | TOR/PRD source | Note |
|---|---|---|---|
| `foundation` | Foundation, Storage & Audit Spine | §5.9, §5.11, §VII | Encrypted DB, mutation pipeline + audit, migrations, shell, integrity/erase. Built first. |
| `onboarding-security` | Onboarding & App Lock | §5.1 | Username start, setup wizard, PIN/biometric lock, Privacy Mode. |
| `accounts` | Account & Wallet Management | §5.2 | Accounts with derived balances; reconcile; delete guard. |
| `categories` | Categories & Tags | §5.4 | Defaults, custom, archive/reorder, delete guard, tags. |
| `transactions` | Transaction Management | §5.3 | Core workflow. Owns `TransactionService`, the sole writer of `txn`. |
| `budgets` | Budgets | §5.5 | Progress, periods, alerts, copy, rollover. First slice of NotificationService lives in BG-3. |
| `goals` | Savings Goals | §5.6 | Goal ledger, linked-account posting, progress, achieved. |
| `recurring` | Recurring & Bill Reminders | §5.7 | Schedules, idempotent generation, WorkManager, reminders, reboot. |
| `insights` | Dashboard & Insights | §5.8 | Dashboard, charts, savings rate, projection, rule-based insights. |
| `reports-export` | Reports & Export | §5.10, §IX | Report framework + 8 reports × 4 formats. |
| `settings-data` | Settings, Audit & Data Control | §5.11, §5.9 | Preferences, audit viewer, erase, diagnostics. |
| `release` | Hardening, QA & Google Play Release | §VII, §X, §XI | Manifest/dependency checks, accessibility, perf suite, signing, Play package, docs. |

## 2. Build order

**Release 1: whole-product walking skeleton**
1. **FD-1** — Walking skeleton: Flutter app opening an encrypted database
2. **FD-2** — Mutation pipeline with transactional audit log
3. **FD-3** — Schema versioning and non-destructive migration framework
4. **FD-4** — App shell, string externalization, money/date utilities
5. **FD-5** — Launch integrity check and erase-all service
6. **OB-1** — Start with a username and see the data-loss notice
7. **AC-1** — Create accounts and see derived balances
8. **CT-1** — Default categories and category list
9. **OB-2** — Initial setup wizard (first account, starting balance, starter categories)
10. **TX-1** — Record an income or expense in ≤3 interactions
11. **TX-2** — Edit and delete a transaction
12. **IN-1** — Home dashboard with balance and period totals
13. **RP-1** — Transaction Register report with CSV export (report framework)

**Release 2: core loop complete**
14. **ST-1** — Settings shell and change username
15. **AC-2** — Edit and archive an account
16. **CT-2** — Create, rename, recolor, and set icons on custom categories
17. **CT-3** — Archive and reorder categories
18. **TX-3** — Filter transactions by date, type, category, account
19. **TX-5** — Transfer between accounts
20. **AC-4** — Reconcile an account balance
21. **AC-3** — Guarded account deletion
22. **CT-4** — Guarded category deletion
23. **CT-5** — Tags on transactions with usage counts
24. **TX-4** — Amount-range, tag, and payee search at scale
25. **TX-6** — Duplicate transaction warning
26. **TX-7** — Split a transaction across categories
27. **ST-2** — Theme, date/number format, first day of week

**Release 3: plan, automate, protect**
28. **BG-1** — Create a monthly category budget and see progress
29. **BG-2** — Weekly, custom-period, and overall budgets
30. **ST-3** — Month start day (payday cycle)
31. **BG-3** — Threshold notifications (first NotificationService slice)
32. **BG-4** — Copy previous period's budgets
33. **BG-5** — Budget rollover
34. **GL-1** — Create, edit, and list savings goals
35. **GL-2** — Contribute to and withdraw from a goal
36. **GL-3** — Post goal movements to a linked savings account
37. **GL-4** — Required monthly contribution
38. **GL-5** — Goal Achieved status and notification
39. **RC-1** — Define recurring schedules
40. **RC-2** — Auto-generate due recurring transactions on launch
41. **RC-3** — Background generation with WorkManager
42. **RC-4** — Skip, edit one occurrence, or end a schedule
43. **RC-5** — Bill reminders as local notifications
44. **RC-6** — Reschedule reminders after device restart
45. **ST-4** — Notification preferences
46. **OB-3** — Optional PIN app lock
47. **OB-4** — Inactivity auto-lock and failed-attempt cooldown
48. **OB-5** — Optional biometric unlock
49. **OB-6** — Privacy Mode (secure window)

**Release 4: insights, reports, control, ship**
50. **IN-2** — Budget status on the dashboard
51. **IN-3** — Spending by category chart and ranked list
52. **IN-4** — Income-vs-expense trend chart
53. **IN-5** — Savings rate and month-end projection
54. **IN-6** — Rule-based plain-language insights
55. **RP-2** — JSON export
56. **RP-3** — Excel (.xlsx) export
57. **RP-4** — PDF export
58. **RP-5** — Income and Expense Statement
59. **RP-6** — Budget vs. Actual Report
60. **RP-7** — Savings Goal Progress Report
61. **RP-8** — Account Balance Summary
62. **RP-9** — Spending Trend and Category Analysis Report
63. **RP-10** — Recurring and Upcoming Bills Report
64. **RP-11** — System Audit Trail Report
65. **ST-5** — Audit log viewer
66. **ST-6** — Erase all data with double confirmation
67. **ST-7** — Diagnostics screen and database-size warning
68. **ST-8** — Persistent "data only on this device" reminder with export shortcut
69. **RL-1** — Release-hardening checks (manifest, SDKs, logs, dependencies)
70. **RL-2** — Accessibility pass (TalkBack, font scaling)
71. **RL-3** — Performance, scale, and crash-safety suite
72. **RL-4** — Signed AAB/APK release pipeline
73. **RL-5** — Google Play release package
74. **RL-6** — Technical documentation and export specifications
75. **RL-7** — Test documentation, user guide, and assumptions sweep

## 3. Full tickets

### Epic: `foundation`

---

**Title:** [FD-1] Walking skeleton — Flutter app opening an encrypted database
**Epic:** `foundation`
**Problem / context:** TOR §VII and §5.9 require an on-device encrypted relational DB with the key in Android Keystore and no network surface. Before any feature, prove the stack end to end on a real device.
**User story:** As the primary user, I want the app to launch and store data privately so that nothing about my finances is readable or leaves my device.
**Acceptance criteria:**
- *Given* a fresh install, *when* the app launches, *then* an SQLCipher database is created with a random key held in Android Keystore (via flutter_secure_storage) and the home screen shows the current schema version.
- *Given* the DB file pulled off the device, *when* opened without the key, *then* it is unreadable.
- *Given* the built release manifest, *when* inspected, *then* it declares no INTERNET permission and Auto Backup/device transfer are disabled.
- *Given* the app running, *when* logs are captured, *then* they contain no username or financial values.
**In scope:** Flutter scaffold with `com.ronnie.pennywise`, minSdk 26, current target SDK; layered folders (presentation/application/domain/data) with platform code behind interfaces; Riverpod; Drift + SQLCipher; key generation and storage; manifest hardening (`allowBackup=false`, `dataExtractionRules`, no INTERNET); CI running analyze + tests.
**Out of scope:** Audit/mutations (FD-2), migrations beyond v1 (FD-3), any feature screen, integrity check (FD-5).
**Technical notes:** `AppDatabase` provider opened lazily with the Keystore key; a `Logger` wrapper that rejects PII fields. This ticket establishes the folder and naming conventions all later tickets follow.
**Definition of done:** As standard.
**Dependencies:** none.

---

**Title:** [FD-2] Mutation pipeline with transactional audit log
**Epic:** `foundation`
**Problem / context:** §5.9 requires transactional writes with no partial saves; §5.11 requires an audit log of all changes. Build the one write path every later ticket uses.
**User story:** As the primary user, I want every change saved all-or-nothing and recorded in an audit log so that my data is never half-written and every change is traceable.
**Acceptance criteria:**
- *Given* a mutation that writes a domain row and an audit entry, *when* it commits, *then* both persist together.
- *Given* the audit insert or domain write throws, *when* the mutation runs, *then* the whole transaction rolls back and nothing is saved.
- *Given* the app is force-killed mid-mutation (test harness), *when* relaunched, *then* no partial rows exist.
- *Given* any UPDATE or DELETE issued on `audit_log`, *when* executed, *then* a DB trigger aborts it.
**In scope:** `audit_log` table + triggers; `runMutation(action, entity, old, new, body)` helper; `AuditEntry` model (ts, action, entity_type, entity_id, old_json, new_json); redaction of secrets (PIN never audited).
**Out of scope:** Audit viewer (ST-5), audit report (RP-11), pruning (none in v1).
**Technical notes:** **Flow: Mutation Pipeline** (the app-wide write rule). Happy path: validate input → `BEGIN` → domain write(s) via owning service → `audit_log` insert → `COMMIT` → emit Drift stream updates → run side effects (notifications). Failure branch: any exception before COMMIT → ROLLBACK, return typed error, no side effects. Risky because partial writes or an audit gap silently break integrity and the audit promise. Every later ticket calls `runMutation`; none inserts into `audit_log` directly.
**Definition of done:** As standard.
**Dependencies:** FD-1.

---

**Title:** [FD-3] Schema versioning and non-destructive migration framework
**Epic:** `foundation`
**Problem / context:** §5.9 requires versioned schema and automatic, non-destructive migration on updates. Set the harness before the schema grows.
**User story:** As the primary user, I want app updates to keep all my data so that I never lose records when the app changes.
**Acceptance criteria:**
- *Given* a v1 database with data, *when* a v2 migration is applied in test, *then* all existing rows are intact.
- *Given* a migration step throws, *when* the app upgrades, *then* the DB stays at the old version and the user sees a plain error screen (no data change).
- *Given* each released schema version, *when* CI runs, *then* a migration test from every prior version passes.
**In scope:** Drift `schemaVersion` + step-by-step `onUpgrade`; schema snapshot fixtures; migration test helper; rule documented: additive only (add columns/tables; never drop or rewrite data in place).
**Out of scope:** Specific feature migrations (each ticket adds its own step).
**Technical notes:** Use drift schema dump/verification tooling. Every ticket that changes tables must add a migration step + test. Migrations run inside a transaction.
**Definition of done:** As standard.
**Dependencies:** FD-1.

---

**Title:** [FD-4] App shell, string externalization, money and date utilities
**Epic:** `foundation`
**Problem / context:** §VII requires externalized English strings and accessibility; §I fixes currency to PHP. Shared basics prevent drift across tickets.
**User story:** As the primary user, I want a consistent, readable app with peso amounts shown correctly so that numbers are clear everywhere.
**Acceptance criteria:**
- *Given* any UI string, *when* the code is reviewed, *then* it comes from the ARB/localization files, with none hard-coded.
- *Given* 123456 centavos, *when* formatted, *then* it displays `₱1,234.56`.
- *Given* the app shell, *when* opened, *then* bottom navigation (Home, Transactions, Budgets, Goals, More) routes to placeholder screens.
- *Given* system font scale at 200%, *when* the shell renders, *then* nothing is clipped.
**In scope:** `Money` value type (centavos), `MoneyFormatter`; `Clock` abstraction; date helpers (UTC storage, local display); l10n setup; navigation shell; light/dark ThemeData scaffolding.
**Out of scope:** Theme/format settings (ST-2), real screens.
**Technical notes:** `Money` is the only way amounts cross layer boundaries. Parsing user input returns centavos or a validation error.
**Definition of done:** As standard.
**Dependencies:** FD-1.

---

**Title:** [FD-5] Launch integrity check and erase-all service
**Epic:** `foundation`
**Problem / context:** §5.9 requires an integrity check on launch and an offer to reset on corruption, since no backup exists; §5.11 requires full erasure. Both need the same destroy-and-recreate service.
**User story:** As the primary user, I want the app to tell me plainly if my data is corrupted and let me reset so that I am not stuck with a broken app.
**Acceptance criteria:**
- *Given* a healthy DB, *when* the app launches, *then* the integrity check passes and the app proceeds normally.
- *Given* a corrupted DB fixture, *when* the app launches, *then* a plain-language message explains the data cannot be repaired and offers Reset (and no other action that hides the problem).
- *Given* the user confirms Reset, *when* it runs, *then* the DB file, Keystore key, and settings are deleted, scheduled jobs/notifications are cancelled, and a new empty database starts at onboarding.
- *Given* the erase service is called, *when* it finishes, *then* no DB file or key remains.
**In scope:** `IntegrityChecker` (`PRAGMA cipher_integrity_check` + `integrity_check`); corruption screen; `EraseAllService` (reusable by ST-6).
**Out of scope:** The Settings erase UI and double confirmation (ST-6).
**Technical notes:** **Flow: Erase & Reset.** Happy path: check passes → continue. Failure branch: check fails → show corruption screen → user confirms → close DB → delete file + WAL/SHM → delete Keystore key + secure-storage entries → cancel WorkManager + notifications → relaunch to onboarding. Risky because it is irreversible and must leave nothing recoverable. Exported files on external storage are unaffected (state this in copy).
**Definition of done:** As standard.
**Dependencies:** FD-1, FD-4.

---

### Epic: `onboarding-security`

---

**Title:** [OB-1] Start with a username and see the data-loss notice
**Epic:** `onboarding-security`
**Problem / context:** §5.1: users start with only a username (no email/password) and must see a one-time notice that data lives only on this device.
**User story:** As the primary user, I want to enter a username and start so that I can use the app immediately without an account.
**Acceptance criteria:**
- *Given* first launch, *when* the app opens, *then* a welcome screen asks for a username only.
- *Given* a username under 2 or over 30 characters (after trim), *when* submitted, *then* it is rejected with a validation message.
- *Given* a valid username, *when* submitted, *then* a one-time notice states data is stored only on this device and is lost on uninstall, data clear, or device loss, and that exports are the only copy, and the user must acknowledge it.
- *Given* acknowledgement, *when* complete, *then* `profile` is saved, audited, and later launches skip onboarding.
**In scope:** `profile` singleton table; onboarding gate; welcome + notice screens; `onboarding_done` setting.
**Out of scope:** Setup wizard (OB-2), username change (ST-1).
**Technical notes:** Via FD-2 `runMutation`. No other fields collected. App-start router reads `profile` to decide the flow.
**Definition of done:** As standard.
**Dependencies:** FD-2, FD-4.

---

**Title:** [OB-2] Initial setup wizard — first account, starting balance, starter categories
**Epic:** `onboarding-security`
**Problem / context:** §5.1 requires guided initial setup: first account/wallet, starting balance, optional starter categories (PHP fixed).
**User story:** As the primary user, I want a short guided setup so that I can record my first transaction right away.
**Acceptance criteria:**
- *Given* onboarding is acknowledged, *when* the wizard opens, *then* it asks for an account name, type, and starting balance in PHP.
- *Given* a valid account, *when* the user continues, *then* the account is created with that opening balance via the account service.
- *Given* the starter-categories step, *when* the user opts in (default on), *then* the default set is seeded; if opted out, none are created.
- *Given* the wizard finishes, *when* done, *then* the user lands on Home showing the greeting and total balance.
**In scope:** 3-step wizard; calls to `AccountService` (AC-1) and `seedDefaultCategories` (CT-1); finish routing.
**Out of scope:** Multiple accounts at setup; custom category creation (CT-2).
**Technical notes:** Wizard writes through the owning services; each step is its own mutation, and resuming after a mid-wizard kill must continue at the first incomplete step.
**Definition of done:** As standard.
**Dependencies:** OB-1, AC-1, CT-1.

---

**Title:** [OB-3] Optional PIN app lock
**Epic:** `onboarding-security`
**Problem / context:** §5.1: optional 4–6 digit PIN, disabled by default, enable/change/disable in Settings.
**User story:** As the primary user, I want to protect the app with a PIN so that others cannot open my finances.
**Acceptance criteria:**
- *Given* a fresh install, *when* Settings opens, *then* app lock is off.
- *Given* the user sets and confirms a 4–6 digit PIN, *when* saved, *then* the lock is enabled and a settings-change audit entry (without the PIN) is written.
- *Given* lock enabled, *when* the app cold-starts, *then* the lock screen appears before any data; a correct PIN unlocks and a wrong PIN shows an error.
- *Given* the user changes or disables the lock, *when* they do, *then* the current PIN is required first.
**In scope:** PIN setup/change/disable screens in Settings; lock screen; salted hash stored in secure storage; lock gate in the app router.
**Out of scope:** Auto-lock timing and cooldown (OB-4), biometric (OB-5), Privacy Mode (OB-6).
**Technical notes:** **Flow: App Lock state machine.** `unlocked ↔ locked`; cold start and resume-after-timeout enter `locked`; correct credential → `unlocked`; five failures → `cooldown` (OB-4). Never store the raw PIN; never audit it. The lock gates the UI only. The DB key stays in Keystore so background work still runs (PRD decision 12). Risky because bypass paths (deep links, resume, back stack) must all route through the gate.
**Definition of done:** As standard.
**Dependencies:** ST-1, FD-2.

---

**Title:** [OB-4] Inactivity auto-lock and failed-attempt cooldown
**Epic:** `onboarding-security`
**Problem / context:** §5.1: lock after a configurable inactivity period (default 60 s) and enforce a cooldown after five consecutive failed PINs.
**User story:** As the primary user, I want the app to re-lock itself and slow down guessing so that a left-open phone stays protected.
**Acceptance criteria:**
- *Given* lock enabled, *when* the app is idle past the configured timeout (default 60 s), *then* it locks.
- *Given* the user picks a different timeout in Settings, *when* saved, *then* it applies immediately.
- *Given* five consecutive wrong PINs, *when* the fifth fails, *then* entry is blocked for a cooldown (30 s, doubling per further five failures, capped at 5 min) with a visible countdown.
- *Given* the app is killed during a cooldown, *when* relaunched, *then* the cooldown persists.
**In scope:** Timeout setting (immediate/15 s/30 s/60 s/5 min); background/resume handling; failure counter + cooldown persisted in secure storage.
**Out of scope:** Biometric (OB-5).
**Technical notes:** See **Flow: App Lock state machine** (OB-3). Measure cooldown with a monotonic clock plus stored value to resist clock changes. A successful unlock resets the counter.
**Definition of done:** As standard.
**Dependencies:** OB-3.

---

**Title:** [OB-5] Optional biometric unlock
**Epic:** `onboarding-security`
**Problem / context:** §5.1 and §VIII: optional Android biometric (fingerprint/face) as part of the app lock.
**User story:** As the primary user, I want to unlock with my fingerprint or face so that unlocking is quick yet secure.
**Acceptance criteria:**
- *Given* PIN lock is enabled and biometrics are enrolled, *when* the user enables biometric unlock, *then* it is offered on the lock screen.
- *Given* biometric fails or is cancelled, *when* on the lock screen, *then* the PIN is still available.
- *Given* the device has no enrolled biometrics, *when* viewing the setting, *then* it is disabled with an explanation.
- *Given* the user disables PIN lock, *when* done, *then* biometric is disabled too.
**In scope:** BiometricPrompt via `local_auth` behind an interface; toggle in Settings; lock-screen integration.
**Out of scope:** Biometric without a PIN fallback.
**Technical notes:** Biometric failure never counts toward the PIN cooldown. Audit the settings change.
**Definition of done:** As standard.
**Dependencies:** OB-3.

---

**Title:** [OB-6] Privacy Mode (secure window)
**Epic:** `onboarding-security`
**Problem / context:** §5.1: when "Privacy Mode" is on, mask amounts in recent-apps preview and block screenshots on sensitive screens.
**User story:** As the primary user, I want Privacy Mode so that my balances cannot be seen in the app switcher or captured by screenshots.
**Acceptance criteria:**
- *Given* Privacy Mode off (default), *when* using the app, *then* screenshots and previews behave normally.
- *Given* Privacy Mode on, *when* a financial screen is shown, *then* the window is secure: screenshots are blocked and the recents preview shows no content.
- *Given* the toggle changes, *when* saved, *then* it applies without restart and is audited.
**In scope:** `FLAG_SECURE` via a platform channel behind an interface; Settings toggle; applied to all financial screens.
**Out of scope:** Per-screen configuration.
**Technical notes:** `FLAG_SECURE` also covers the recents thumbnail. Keep the native code isolated for a future iOS port.
**Definition of done:** As standard.
**Dependencies:** ST-1.

---

### Epic: `accounts`

---

**Title:** [AC-1] Create accounts and see derived balances
**Epic:** `accounts`
**Problem / context:** §5.2. Module walking skeleton: create an account and view its computed balance.
**User story:** As the primary user, I want to create accounts of different types with an opening balance so that I can track where my money is held.
**Acceptance criteria:**
- *Given* the account form, *when* the user enters a name, a type (Cash/Bank/E-Wallet/Credit Card/Savings), and an opening balance, *then* it saves and appears in the account list.
- *Given* an account, *when* viewed, *then* current balance = opening + Σ inflows − Σ outflows (verified with fixture transactions).
- *Given* a negative opening balance on a non-Credit-Card type, *when* submitted, *then* it is rejected.
- *Given* creation, *when* saved, *then* it is audited.
**In scope:** `account` table; `AccountService`; create form; list with derived balance query; migration.
**Out of scope:** Edit/archive (AC-2), delete (AC-3), reconcile (AC-4), transfers (TX-5).
**Technical notes:** Balance is never stored (see DOMAIN-MODEL). Uses `runMutation`. Archived accounts are excluded from totals only where a later ticket says so.
**Definition of done:** As standard.
**Dependencies:** FD-2, FD-3, FD-4.

---

**Title:** [AC-2] Edit and archive an account
**Epic:** `accounts`
**Problem / context:** §5.2: edit and archive accounts.
**User story:** As the primary user, I want to rename, correct, and archive accounts so that my list stays accurate without losing history.
**Acceptance criteria:**
- *Given* an account, *when* name/type/opening balance are edited, *then* changes save and balances recompute.
- *Given* an account is archived, *when* picking an account for new entries, *then* it is hidden but its history stays visible.
- *Given* an archived account, *when* unarchived, *then* it returns to pickers.
- *Given* any change, *when* saved, *then* the audit entry holds old and new values.
**In scope:** Edit form, archive/unarchive, archived section in the list.
**Out of scope:** Delete (AC-3).
**Technical notes:** `archived_at` nullable column. Pickers filter on it.
**Definition of done:** As standard.
**Dependencies:** AC-1.

---

**Title:** [AC-3] Guarded account deletion
**Epic:** `accounts`
**Problem / context:** §5.2: an account with transactions cannot be deleted unless archived or its transactions are reassigned.
**User story:** As the primary user, I want safe account deletion so that I never orphan or lose transactions by accident.
**Acceptance criteria:**
- *Given* an account with no transactions, *when* the user confirms delete, *then* it is removed and audited.
- *Given* an account with transactions, *when* the user tries to delete, *then* delete is blocked and Archive or Reassign is offered.
- *Given* Reassign to another active account, *when* confirmed, *then* all its transactions move in one transaction, balances update, and the audit records the move.
- *Given* a reassign target equal to the source, *when* chosen, *then* it is rejected.
**In scope:** Delete flow with guard; reassign action.
**Out of scope:** Transfer-pair semantics on reassign beyond keeping both legs valid (see technical notes).
**Technical notes:** Reassign calls `TransactionService.reassignAccount` (sole writer of `txn`). If a transfer leg would end up with both legs on the same account, block with a message.
**Definition of done:** As standard.
**Dependencies:** AC-2, TX-1, TX-5.

---

**Title:** [AC-4] Reconcile an account balance
**Epic:** `accounts` · **Also touches:** `transactions`
**Problem / context:** §5.2: enter the actual balance and create a labelled adjustment for any difference.
**User story:** As the primary user, I want to reconcile an account to its real balance so that the app matches my bank or wallet.
**Acceptance criteria:**
- *Given* an account, *when* the user enters an actual balance, *then* the difference from the current balance is shown before confirming.
- *Given* a non-zero difference, *when* confirmed, *then* an `adjustment` transaction labelled "Reconciliation adjustment" is created and the balance equals the entered value.
- *Given* a zero difference, *when* confirmed, *then* no transaction is created.
- *Given* an adjustment, *when* reports and the dashboard compute totals, *then* it is not counted as income or expense.
**In scope:** Reconcile screen; adjustment creation via `TransactionService`; audit.
**Out of scope:** Reconciliation history screen.
**Technical notes:** `type=adjustment`, `flow` from the sign of the difference. Uses **Flow: Mutation Pipeline** (FD-2). Account Balance Summary (RP-8) shows adjustments in their own column.
**Definition of done:** As standard.
**Dependencies:** AC-1, TX-1.

---

### Epic: `categories`

---

**Title:** [CT-1] Default categories and category list
**Epic:** `categories`
**Problem / context:** §5.4: provide a default set of income and expense categories. Module walking skeleton.
**User story:** As the primary user, I want sensible default categories so that I can start categorizing immediately.
**Acceptance criteria:**
- *Given* the seed use case runs, *when* invoked, *then* it creates the default expense categories (e.g. Food, Transport, Utilities, Rent, Health, Education, Entertainment) and income categories (e.g. Salary, Freelance, Gifts, Other Income).
- *Given* the seed runs twice, *when* invoked again, *then* no duplicates appear.
- *Given* the category screen, *when* opened, *then* categories are listed by kind with subcategories nested.
- *Given* no categories exist, *when* the screen opens, *then* a button offers to add the defaults.
**In scope:** `category` table (parent_id for one level); `CategoryService.seedDefaultCategories`; list screen; migration.
**Out of scope:** Create/edit (CT-2), archive/reorder (CT-3), delete (CT-4).
**Technical notes:** Defaults live in a data file keyed by stable slug, not translated strings. Seeding goes through `runMutation`.
**Definition of done:** As standard.
**Dependencies:** FD-2, FD-3, FD-4.

---

**Title:** [CT-2] Create, rename, recolor, and set icons on custom categories
**Epic:** `categories`
**Problem / context:** §5.4: custom categories and subcategories with color and icon.
**User story:** As the primary user, I want to create and style my own categories so that they match how I think about money.
**Acceptance criteria:**
- *Given* the form, *when* the user enters a name, kind, color, and icon, *then* a category saves and appears in the list and pickers.
- *Given* a parent category, *when* a subcategory is added, *then* it nests one level (a subcategory cannot have children).
- *Given* a duplicate name within the same parent and kind, *when* submitted, *then* it is rejected.
- *Given* rename/recolor/icon edits, *when* saved, *then* they persist and are audited with old/new values.
**In scope:** Create/edit form; icon and color pickers; validation.
**Out of scope:** Archive/reorder (CT-3), delete (CT-4).
**Technical notes:** Icons from a bundled icon set (no network). Colors stored as ARGB ints.
**Definition of done:** As standard.
**Dependencies:** CT-1.

---

**Title:** [CT-3] Archive and reorder categories
**Epic:** `categories`
**Problem / context:** §5.4: archive and reorder custom categories and subcategories.
**User story:** As the primary user, I want to hide unused categories and order the rest so that pickers show what I use.
**Acceptance criteria:**
- *Given* a category, *when* archived, *then* it disappears from pickers but stays on past transactions and reports.
- *Given* an archived category, *when* unarchived, *then* it returns.
- *Given* the list, *when* the user drag-reorders, *then* the new order persists and is used by pickers.
- *Given* any change, *when* saved, *then* it is audited.
**In scope:** `archived_at`, `sort_order` handling; drag-reorder UI; archived section.
**Out of scope:** Delete (CT-4).
**Technical notes:** Reorder writes all affected `sort_order` values in one mutation.
**Definition of done:** As standard.
**Dependencies:** CT-2.

---

**Title:** [CT-4] Guarded category deletion
**Epic:** `categories` · **Also touches:** `transactions`
**Problem / context:** §5.4: a category in use must have its transactions reassigned or be archived before deletion.
**User story:** As the primary user, I want safe category deletion so that no transaction loses its category.
**Acceptance criteria:**
- *Given* a category with no transactions, splits, or budgets, *when* the user confirms delete, *then* it is deleted and audited.
- *Given* a category used by transactions or splits, *when* delete is attempted, *then* it is blocked and Reassign or Archive is offered.
- *Given* Reassign to a same-kind category, *when* confirmed, *then* all affected transactions and splits move in one mutation and the audit records it.
- *Given* a category with budgets, *when* delete is attempted, *then* the user is told to remove its budgets first (or archive).
**In scope:** Delete flow with guard; reassign.
**Out of scope:** Budget removal UI beyond what BG-2 provides.
**Technical notes:** Reassign calls `TransactionService.reassignCategory` (sole `txn`/`txn_split` writer).
**Definition of done:** As standard.
**Dependencies:** CT-3, TX-1.

---

**Title:** [CT-5] Tags on transactions with usage counts
**Epic:** `categories` · **Also touches:** `transactions`
**Problem / context:** §5.4: free-form tags on transactions, listed with usage counts for filtering.
**User story:** As the primary user, I want to tag transactions so that I can group them across categories.
**Acceptance criteria:**
- *Given* the transaction form, *when* the user types a tag, *then* existing tags autocomplete and new ones are created on save.
- *Given* tags exist, *when* the Tags screen opens, *then* each tag shows its usage count.
- *Given* a tag is removed from its last transaction, *when* viewed, *then* its count is 0 and it can be deleted.
- *Given* tag changes on a transaction, *when* saved, *then* they are included in that transaction's audit entry.
**In scope:** `tag`, `txn_tag` tables; tag input on the form and detail; Tags screen with counts; delete of unused tags.
**Out of scope:** Filtering by tag (TX-4).
**Technical notes:** Tag writes go through `TransactionService` as part of the transaction mutation; tag names are case-insensitive unique.
**Definition of done:** As standard.
**Dependencies:** TX-1.

---

### Epic: `transactions`

---

**Title:** [TX-1] Record an income or expense in ≤3 interactions
**Epic:** `transactions`
**Problem / context:** §5.3, the core workflow. Module walking skeleton: record and see a transaction, fully offline, persisted before success is shown.
**User story:** As the primary user, I want to record income or an expense in a few taps so that I can capture it the moment it happens.
**Acceptance criteria:**
- *Given* the Home screen, *when* the user taps Add, enters an amount, and taps Save (account and category default to last used), *then* the transaction is recorded in ≤3 interactions.
- *Given* a save, *when* the mutation commits, *then* the success message appears only after the row and audit entry are persisted, and the account balance updates immediately.
- *Given* amount ≤ 0, or a missing account/category, *when* saving, *then* it is blocked with a validation message and nothing is saved.
- *Given* a DB failure during save, *when* it occurs, *then* an error shows and nothing is saved.
- *Given* a saved transaction, *when* the Transactions list opens, *then* it appears, grouped by date, newest first.
**In scope:** `txn` table + indexes; `TransactionService` (sole writer); add form (amount, date/time, account, category, optional payee, optional note); basic date-grouped list; migration.
**Out of scope:** Edit/delete (TX-2), filters (TX-3, TX-4), transfers (TX-5), duplicates (TX-6), splits (TX-7), tags (CT-5).
**Technical notes:** Uses **Flow: Mutation Pipeline** (FD-2). `type` ∈ income/expense, `flow` in/out. Index `occurred_at`, `account_id`, `category_id`. Save-time ≤300 ms is verified in RL-3. The last-used defaults live in `app_setting`.
**Definition of done:** As standard.
**Dependencies:** AC-1, CT-1, FD-2, FD-4.

---

**Title:** [TX-2] Edit and delete a transaction
**Epic:** `transactions`
**Problem / context:** §5.3: edit and delete, with balances, budgets, and insights updating immediately and every change audited.
**User story:** As the primary user, I want to correct or remove a transaction so that my records stay accurate.
**Acceptance criteria:**
- *Given* a transaction, *when* any field is edited and saved, *then* the change persists, balances update immediately, and the audit holds old and new values.
- *Given* a transaction, *when* the user confirms delete, *then* it is removed and the audit stores its prior values.
- *Given* a transfer or adjustment, *when* opened for edit, *then* it follows its own rules (TX-5 for transfers; adjustments are deletable but not edited).
- *Given* an edit or delete, *when* committed, *then* dependent streams (dashboard, budget progress) refresh.
**In scope:** Edit form reuse; delete with confirmation; audit; stream refresh.
**Out of scope:** Transfer-pair edit/delete logic (TX-5); undo.
**Technical notes:** Via **Flow: Mutation Pipeline**. Edits on auto-generated rows (RC-2) follow the same path and keep their `auto_generated` flag.
**Definition of done:** As standard.
**Dependencies:** TX-1.

---

**Title:** [TX-3] Filter transactions by date, type, category, and account
**Epic:** `transactions`
**Problem / context:** §5.3 search/filtering. First slice: the common filters and the query object later filters extend.
**User story:** As the primary user, I want to filter my transactions so that I can review specific activity quickly.
**Acceptance criteria:**
- *Given* the list, *when* the user sets a date range, *then* only transactions in range show.
- *Given* a type filter (income/expense/transfer/adjustment), *when* applied, *then* only that type shows.
- *Given* category and/or account filters, *when* combined, *then* results satisfy all of them (AND).
- *Given* any filter set, *when* cleared, *then* the full list returns.
**In scope:** `TransactionQuery` object; filter sheet UI; indexed queries; active-filter chips.
**Out of scope:** Amount range, tag, payee (TX-4).
**Technical notes:** Built on Drift query builder; all filters push down to SQL, none in Dart. Reused by dashboard drill-down (IN-3) and reports (RP-1).
**Definition of done:** As standard.
**Dependencies:** TX-1.

---

**Title:** [TX-4] Amount-range, tag, and payee search at scale
**Epic:** `transactions`
**Problem / context:** §5.3: also filter by amount range, tag, payee, with results in ≤1 s at 50,000 records.
**User story:** As the primary user, I want to search by amount, tag, and payee so that I can find any past transaction fast.
**Acceptance criteria:**
- *Given* an amount range, *when* applied, *then* only matching amounts show.
- *Given* a tag filter (including from tapping a tag on the Tags screen), *when* applied, *then* only transactions with that tag show.
- *Given* a payee search term, *when* typed, *then* transactions whose payee contains it (case-insensitive) show.
- *Given* a 50,000-row synthetic dataset, *when* any single or combined filter runs, *then* results return in ≤1 s.
**In scope:** Extend `TransactionQuery`; indexes (including normalized payee); synthetic data generator hook for tests.
**Out of scope:** Full-text search over notes.
**Technical notes:** Add a `payee_normalized` column via migration; LIKE on indexed column (FTS5 only if the benchmark fails). Full benchmark in RL-3.
**Definition of done:** As standard.
**Dependencies:** TX-3, CT-5.

---

**Title:** [TX-5] Transfer between accounts
**Epic:** `transactions` · **Also touches:** `accounts`
**Problem / context:** §5.2/§5.3: transfers are a linked pair of entries that do not count as income or expense.
**User story:** As the primary user, I want to move money between my accounts so that balances stay right without inflating income or expenses.
**Acceptance criteria:**
- *Given* two different accounts and an amount, *when* saved, *then* two `transfer` rows (one `out`, one `in`) share a `transfer_group_id` and both balances update.
- *Given* the same source and destination, *when* submitted, *then* it is rejected.
- *Given* a transfer, *when* edited or deleted, *then* both legs change together in one transaction.
- *Given* totals on the dashboard, budgets, and reports, *when* computed, *then* transfers are excluded from income and expense.
**In scope:** Transfer form (from, to, amount, date, note); paired create/edit/delete; one audit entry per transfer group.
**Out of scope:** Goal-linked transfers (GL-3).
**Technical notes:** Via **Flow: Mutation Pipeline**: both legs plus the audit entry in one transaction. `TransactionService.createTransfer` is reused by GL-3.
**Definition of done:** As standard.
**Dependencies:** TX-1, AC-1.

---

**Title:** [TX-6] Duplicate transaction warning
**Epic:** `transactions`
**Problem / context:** §5.3: warn on a possible duplicate (same amount, account, category) within 5 minutes.
**User story:** As the primary user, I want a warning on likely duplicates so that I don't double-record by accident.
**Acceptance criteria:**
- *Given* a transaction with the same amount, account, and category entered within 5 minutes of an existing one, *when* the user saves, *then* a warning shows with Save anyway and Cancel.
- *Given* the user chooses Save anyway, *when* confirmed, *then* it saves normally.
- *Given* more than 5 minutes have elapsed, or any field differs, *when* saving, *then* no warning shows.
- *Given* transfers and auto-generated entries, *when* saving, *then* no warning applies.
**In scope:** Duplicate check on add (entry time `created_at`, window 5 min, constant in config).
**Out of scope:** Duplicate detection on edit.
**Technical notes:** Indexed lookup (account_id, created_at). Warning is advisory, not a block.
**Definition of done:** As standard.
**Dependencies:** TX-1.

---

**Title:** [TX-7] Split a transaction across categories
**Epic:** `transactions` · **Also touches:** `categories`
**Problem / context:** §5.3: split one transaction across multiple categories; splits must equal the total.
**User story:** As the primary user, I want to split one purchase across categories so that budgets and insights reflect what I really spent on.
**Acceptance criteria:**
- *Given* the form, *when* the user enables Split, *then* they add ≥2 lines (category + amount) and see a live "remaining" amount.
- *Given* split totals not equal to the transaction amount, *when* saving, *then* it is blocked with a message.
- *Given* a saved split, *when* budgets and category insights compute, *then* each split amount counts under its own category.
- *Given* a split transaction, *when* edited, *then* the splits can change and the audit holds old/new splits.
**In scope:** `txn_split` table; split UI; validation; `category_id` null on the parent when split.
**Out of scope:** Splitting transfers or adjustments.
**Technical notes:** Sums exactly in centavos; via **Flow: Mutation Pipeline**. Budget/insight queries (BG-1, IN-3) must read splits when present.
**Definition of done:** As standard.
**Dependencies:** TX-2, CT-1.

---

### Epic: `budgets`

---

**Title:** [BG-1] Create a monthly category budget and see progress
**Epic:** `budgets`
**Problem / context:** §5.5. Module walking skeleton: a monthly budget per expense category with live progress; also the first slice of `PeriodResolver`.
**User story:** As the primary user, I want to set a monthly limit for a category and see how much I've spent so that I can control spending.
**Acceptance criteria:**
- *Given* the form, *when* the user picks an expense category and a limit in PHP, *then* a budget for the current month saves.
- *Given* a budget, *when* viewed, *then* it shows spent, remaining, and % consumed, computed from that period's expenses (transfers/adjustments excluded; splits counted under their category).
- *Given* a new or edited transaction, *when* saved, *then* progress updates immediately.
- *Given* spending above the limit, *when* viewed, *then* remaining shows negative and is visibly flagged.
**In scope:** `budget` table; `BudgetService`; `PeriodResolver` (calendar month, start day 1); create form; budget list with progress; audit; migration.
**Out of scope:** Weekly/custom/overall (BG-2), notifications (BG-3), copy (BG-4), rollover (BG-5), custom month start (ST-3).
**Technical notes:** Progress is a reactive Drift query joined on `txn` + `txn_split`. `PeriodResolver` is the single source of period boundaries (PRD decision 9).
**Definition of done:** As standard.
**Dependencies:** TX-1, CT-1.

---

**Title:** [BG-2] Weekly, custom-period, and overall budgets
**Epic:** `budgets`
**Problem / context:** §5.5: budgets per category or overall, for weekly, monthly, or custom periods.
**User story:** As the primary user, I want budgets for different periods and an overall cap so that I can plan the way I actually spend.
**Acceptance criteria:**
- *Given* the form, *when* the user picks Weekly, *then* the budget covers the current week per the first-day-of-week setting (default Monday).
- *Given* a custom start and end date, *when* saved, *then* progress is computed over that range.
- *Given* an overall budget (no category), *when* viewed, *then* progress counts all expenses in the period.
- *Given* an overlapping budget for the same category/overall, *when* creating, *then* it is rejected; edit and delete work and are audited.
**In scope:** `period_type`, explicit `period_start`/`period_end`; overall budgets (`category_id` null); edit/delete; overlap validation.
**Out of scope:** Alerts (BG-3), copy (BG-4), rollover (BG-5).
**Technical notes:** `PeriodResolver` gains weekly and custom support and reads `first_day_of_week` from settings (ST-2 writes it).
**Definition of done:** As standard.
**Dependencies:** BG-1.

---

**Title:** [BG-3] Threshold notifications (first NotificationService slice)
**Epic:** `budgets` · **Also touches:** `foundation`
**Problem / context:** §5.5: local notifications at a configurable warning threshold (default 80%) and at 100%. This is the first consumer of the shared NotificationService (goals and recurring reuse it).
**User story:** As the primary user, I want to be notified as I near or exceed a budget so that I can adjust before it is too late.
**Acceptance criteria:**
- *Given* a budget with a warning threshold (default 80%), *when* spending first reaches it, *then* one local notification fires.
- *Given* spending reaches 100%, *when* it does, *then* an "exceeded" notification fires once.
- *Given* a transaction edit/delete drops spending below a threshold, *when* committed, *then* that alert flag resets so it can fire again.
- *Given* Android 13+ and permission not granted, *when* the first alert is enabled, *then* the runtime permission is requested; if denied, the app shows an in-app banner and keeps working.
**In scope:** `NotificationService` (channel, show, permission request, deep link to budget); `warn_pct`, `warn_notified_at`, `exceeded_notified_at` columns; threshold setting per budget; evaluation after commit.
**Out of scope:** Scheduled notifications and exact alarms (RC-5), notification preferences screen (ST-4).
**Technical notes:** Evaluation runs as a side effect after COMMIT in **Flow: Mutation Pipeline**; never inside the transaction. The service is behind an interface for a future iOS port.
**Definition of done:** As standard.
**Dependencies:** BG-1.

---

**Title:** [BG-4] Copy previous period's budgets
**Epic:** `budgets`
**Problem / context:** §5.5: copy the previous period's budgets to the new period with one action.
**User story:** As the primary user, I want to copy last period's budgets in one tap so that I don't re-enter them.
**Acceptance criteria:**
- *Given* the previous period has budgets and the current period has none, *when* the user taps Copy, *then* matching budgets are created for the current period with the same limits and thresholds.
- *Given* some budgets already exist in the current period, *when* copying, *then* existing ones are skipped (no duplicates).
- *Given* no previous budgets, *when* the action is tapped, *then* a message explains there is nothing to copy.
- *Given* the copy, *when* done, *then* one audit entry lists the created budgets.
**In scope:** Copy action; period derivation via `PeriodResolver`; skip-existing logic.
**Out of scope:** Rollover amounts (BG-5).
**Technical notes:** Single mutation for all created rows. Weekly and custom periods copy to the next equivalent period.
**Definition of done:** As standard.
**Dependencies:** BG-2.

---

**Title:** [BG-5] Budget rollover
**Epic:** `budgets`
**Problem / context:** §5.5: unused budget rolls over to the next period when rollover is enabled per budget.
**User story:** As the primary user, I want unused budget to carry forward so that careful months give me room later.
**Acceptance criteria:**
- *Given* a budget with rollover enabled, *when* the next period's budget is created via Copy, *then* its `rollover_in` equals the unused amount (limit + incoming rollover − spent, minimum 0).
- *Given* a rollover budget, *when* viewed, *then* the effective limit (limit + rollover_in) is shown and used for progress and alerts.
- *Given* overspending, *when* rolled over, *then* nothing negative carries.
- *Given* rollover is off, *when* copying, *then* `rollover_in` is 0.
**In scope:** `rollover`, `rollover_in_centavos` columns; toggle; effective-limit calculation; snapshot at copy time.
**Out of scope:** Retroactive recalculation of past periods.
**Technical notes:** The snapshot is taken at copy time (PRD decision 7), so later edits to the prior period don't change it. Alerts in BG-3 use the effective limit.
**Definition of done:** As standard.
**Dependencies:** BG-4, BG-3.

---

### Epic: `goals`

---

**Title:** [GL-1] Create, edit, and list savings goals
**Epic:** `goals`
**Problem / context:** §5.6. Module walking skeleton: create goals and see them listed with progress.
**User story:** As the primary user, I want to define savings goals so that I have clear targets to work toward.
**Acceptance criteria:**
- *Given* the form, *when* the user enters a name, a target > 0, an optional target date, and an optional linked Savings account, *then* the goal saves and is listed at 0%.
- *Given* a goal, *when* edited or deleted, *then* changes persist and are audited (delete asks for confirmation and removes its entries).
- *Given* the linked-account picker, *when* opened, *then* only active Savings-type accounts are offered.
- *Given* a target ≤ 0, *when* submitted, *then* it is rejected.
**In scope:** `goal` table; `GoalService`; create/edit/delete; list with percent and remaining; migration.
**Out of scope:** Contributions (GL-2), linked posting (GL-3).
**Technical notes:** The linked account is stored now but has no effect until GL-3.
**Definition of done:** As standard.
**Dependencies:** AC-1, FD-2, FD-3.

---

**Title:** [GL-2] Contribute to and withdraw from a goal
**Epic:** `goals`
**Problem / context:** §5.6: contributions and withdrawals recorded in the goal's history; progress as % achieved and remaining.
**User story:** As the primary user, I want to add or take money from a goal so that progress reflects what I've saved.
**Acceptance criteria:**
- *Given* a goal, *when* the user records a contribution, *then* a `goal_entry` saves and balance, percent, and remaining update.
- *Given* a withdrawal larger than the goal balance, *when* submitted, *then* it is rejected.
- *Given* the goal detail, *when* opened, *then* the history lists entries newest first with date, kind, amount, and note.
- *Given* any entry, *when* saved, *then* it is audited.
**In scope:** `goal_entry` table; contribute/withdraw forms; history list; balance = Σcontrib − Σwithdraw.
**Out of scope:** Posting to accounts (GL-3), Achieved status (GL-5).
**Technical notes:** Via **Flow: Mutation Pipeline**. For goals with no linked account, this ledger is the whole feature (PRD decision 6).
**Definition of done:** As standard.
**Dependencies:** GL-1.

---

**Title:** [GL-3] Post goal movements to a linked savings account
**Epic:** `goals` · **Also touches:** `transactions`, `accounts`
**Problem / context:** §5.6: contributions/withdrawals are reflected in the linked account balance where applicable.
**User story:** As the primary user, I want contributions to move real money into my linked savings account so that my account balances match my goal.
**Acceptance criteria:**
- *Given* a goal linked to a Savings account, *when* the user contributes from a chosen source account, *then* a transfer pair (source → linked) and the `goal_entry` are created together and both balances update.
- *Given* a withdrawal, *when* the user picks a destination account, *then* a transfer (linked → destination) and entry are created together.
- *Given* the source equals the linked account, *when* submitted, *then* it is rejected.
- *Given* any step fails, *when* the mutation runs, *then* nothing is saved (no entry without its transfer).
**In scope:** Source/destination picker on contribute/withdraw when the goal is linked; `goal_entry.transfer_group_id`.
**Out of scope:** Editing or deleting individual goal entries.
**Technical notes:** Calls `TransactionService.createTransfer` (TX-5) in the same `runMutation` transaction as the `goal_entry` insert (**Flow: Mutation Pipeline**). The transfer is excluded from income/expense as usual.
**Definition of done:** As standard.
**Dependencies:** GL-2, TX-5.

---

**Title:** [GL-4] Required monthly contribution
**Epic:** `goals`
**Problem / context:** §5.6: when a target date is set, show the required monthly contribution.
**User story:** As the primary user, I want to know how much to save each month so that I reach my goal on time.
**Acceptance criteria:**
- *Given* a goal with a future target date and remaining amount, *when* viewed, *then* it shows remaining ÷ months left (rounded up to the next centavo, minimum 1 month).
- *Given* a goal with no target date, *when* viewed, *then* the figure is hidden.
- *Given* a past target date with remaining > 0, *when* viewed, *then* the goal is flagged overdue instead.
- *Given* the balance changes, *when* saved, *then* the figure updates.
**In scope:** Pure calculation function with unit tests; display on list and detail.
**Out of scope:** Projected completion date for reports (RP-7).
**Technical notes:** Months-left counts partial months as 1; unit-test month-end edge cases.
**Definition of done:** As standard.
**Dependencies:** GL-2.

---

**Title:** [GL-5] Goal Achieved status and notification
**Epic:** `goals`
**Problem / context:** §5.6: mark a goal Achieved when its balance reaches the target and notify locally.
**User story:** As the primary user, I want to be told when I've hit a goal so that I can celebrate and plan the next one.
**Acceptance criteria:**
- *Given* a contribution brings balance ≥ target, *when* committed, *then* the goal shows "Achieved" and one local notification fires.
- *Given* a later withdrawal drops it below target, *when* committed, *then* it returns to active.
- *Given* the goal was already notified, *when* it re-achieves, *then* no second notification fires.
- *Given* notification permission is denied, *when* achieved, *then* the in-app status still shows.
**In scope:** Derived status; `achieved_notified_at`; notification via `NotificationService`.
**Out of scope:** Notification preferences (ST-4).
**Technical notes:** Evaluated after COMMIT (**Flow: Mutation Pipeline**). Status is derived, never stored, except the notified timestamp.
**Definition of done:** As standard.
**Dependencies:** GL-2, BG-3.

---

### Epic: `recurring`

---

**Title:** [RC-1] Define recurring schedules
**Epic:** `recurring`
**Problem / context:** §5.7. Module walking skeleton: define recurring income/expense schedules and see their next due date.
**User story:** As the primary user, I want to set up repeating income and bills so that I don't enter them by hand each time.
**Acceptance criteria:**
- *Given* the form, *when* the user sets kind, amount, account, category, frequency (daily/weekly/monthly/yearly/custom interval), start date, and optional end date, *then* the schedule saves and lists its next due date.
- *Given* a monthly schedule starting on the 31st, *when* next dates are computed, *then* shorter months clamp to their last day.
- *Given* an end date before the start date, *when* submitted, *then* it is rejected.
- *Given* creation, *when* saved, *then* it is audited.
**In scope:** `recurring_schedule` table; `RecurringService`; `RecurrenceCalculator` (pure, unit-tested: leap years, month-end clamping, custom intervals); form and list; migration.
**Out of scope:** Generating transactions (RC-2), exceptions (RC-4), reminders (RC-5).
**Technical notes:** Due dates are date-only (device-local). The calculator is the single source of due-date logic.
**Definition of done:** As standard.
**Dependencies:** AC-1, CT-1, FD-2, FD-3.

---

**Title:** [RC-2] Auto-generate due recurring transactions on launch
**Epic:** `recurring` · **Also touches:** `transactions`
**Problem / context:** §5.7: generate due recurring transactions automatically, including those missed while the app was closed, each marked "auto-generated".
**User story:** As the primary user, I want due recurring items recorded for me so that my records stay complete without manual entry.
**Acceptance criteria:**
- *Given* a monthly schedule last generated 3 months ago, *when* the app launches, *then* the 3 missed occurrences are created, each with `occurred_at` on its due date and marked auto-generated.
- *Given* generation runs twice for the same period, *when* repeated, *then* no duplicates are created.
- *Given* a schedule with an end date, *when* generating, *then* nothing is created after it.
- *Given* generated transactions, *when* balances/budgets/dashboard compute, *then* they count like normal ones.
**In scope:** `GenerateDueOccurrences` use case; launch hook; `is_auto_generated`, `recurring_schedule_id`, `recurring_due_date` columns on `txn` with a unique index; audit entries.
**Out of scope:** Background execution (RC-3), skip/edit exceptions (RC-4).
**Technical notes:** **Flow: Recurring Generation.** Happy path: on trigger → for each active schedule compute due dates ≤ today → for each due date not yet present, `TransactionService.create(auto)` in its own `runMutation`. Failure/race branch: a concurrent trigger (launch + WorkManager) → the unique `(schedule_id, due_date)` index rejects the second insert, which is treated as already done, so no duplicate and no crash. Risky because duplicates or gaps silently corrupt balances; correctness is enforced at the DB level, not by flags.
**Definition of done:** As standard.
**Dependencies:** RC-1, TX-1.

---

**Title:** [RC-3] Background generation with WorkManager
**Epic:** `recurring`
**Problem / context:** §5.7 and §VIII: generate via launch or Android background execution (WorkManager).
**User story:** As the primary user, I want recurring items recorded even if I don't open the app so that balances are current when I do.
**Acceptance criteria:**
- *Given* the app is installed, *when* scheduled, *then* a periodic WorkManager job (about daily) calls the same generation use case.
- *Given* the job and a foreground launch run at the same time, *when* both execute, *then* no duplicates result.
- *Given* the app lock is enabled, *when* the job runs, *then* it still works (it needs no PIN).
- *Given* the job fails, *when* it errors, *then* it is retried by WorkManager and no partial rows exist.
**In scope:** WorkManager registration; background isolate opening the encrypted DB with the Keystore key; unique-work policy.
**Out of scope:** Exact timing guarantees; reminders (RC-5).
**Technical notes:** Reuses **Flow: Recurring Generation** (RC-2). Document battery-optimization caveats in RL-6. Cancel the job in the erase service (FD-5).
**Definition of done:** As standard.
**Dependencies:** RC-2.

---

**Title:** [RC-4] Skip, edit one occurrence, or end a schedule
**Epic:** `recurring` · **Also touches:** `transactions`
**Problem / context:** §5.7: skip, edit a single occurrence, or end a schedule without altering past records.
**User story:** As the primary user, I want to skip or adjust one occurrence, or stop a schedule, so that changes in my life don't corrupt history.
**Acceptance criteria:**
- *Given* an upcoming occurrence, *when* the user skips it, *then* it is never generated and past records are untouched.
- *Given* an upcoming occurrence, *when* edited (amount/category/note), *then* only that occurrence is generated with the overrides.
- *Given* the user ends a schedule, *when* confirmed, *then* `ended_at` is set and nothing generates afterwards; past transactions remain.
- *Given* the schedule itself is edited, *when* saved, *then* the change applies to future occurrences only.
**In scope:** `recurring_exception` table; skip/edit-one/end UI; future-only schedule edits; audit.
**Out of scope:** Bulk-editing past generated transactions (use TX-2).
**Technical notes:** The generator (RC-2) consults exceptions before inserting. Unique `(schedule_id, due_date)` on exceptions.
**Definition of done:** As standard.
**Dependencies:** RC-2.

---

**Title:** [RC-5] Bill reminders as local notifications
**Epic:** `recurring` · **Also touches:** `budgets` (NotificationService)
**Problem / context:** §5.7: reminders 1–7 days before due, as local notifications, including the Android 13+ permission and exact-alarm handling.
**User story:** As the primary user, I want a reminder before a bill is due so that I never miss a payment.
**Acceptance criteria:**
- *Given* a schedule with a reminder of N days (1–7), *when* saved, *then* a local notification is scheduled for N days before each upcoming due date at 9:00 local time.
- *Given* Android 13+ and notification permission missing, *when* the user enables a reminder, *then* it requests permission; if denied, an in-app banner explains reminders won't fire.
- *Given* the device requires exact-alarm permission, *when* unavailable, *then* the app falls back to inexact scheduling and says so.
- *Given* a schedule is edited, skipped, or ended, *when* saved, *then* its pending reminders are updated or cancelled.
**In scope:** `reminder_days_before`; scheduler with deterministic notification ids; exact-alarm handling; extends `NotificationService`.
**Out of scope:** Reboot rescheduling (RC-6), preferences (ST-4).
**Technical notes:** **Flow: Reminder Scheduling.** Happy path: schedule saved → compute upcoming due dates (next 60 days) → register notifications by id `hash(schedule_id, due_date)`. Failure branches: permission denied → banner, nothing scheduled; exact alarm unavailable → inexact. Re-register on every launch (idempotent: same ids overwrite). Risky because Android silently drops reminders across OS versions and reboots.
**Definition of done:** As standard.
**Dependencies:** RC-1, BG-3.

---

**Title:** [RC-6] Reschedule reminders after device restart
**Epic:** `recurring`
**Problem / context:** §5.7: reschedule pending reminders after a device restart.
**User story:** As the primary user, I want reminders to survive a phone restart so that I still get them.
**Acceptance criteria:**
- *Given* pending reminders, *when* the device reboots, *then* all are re-registered without opening the app.
- *Given* the receiver runs several times, *when* it re-registers, *then* no duplicate notifications result.
- *Given* notifications are disabled, *when* the receiver runs, *then* nothing is scheduled.
- *Given* the DB cannot be opened, *when* the receiver runs, *then* it fails safely and retries on next launch.
**In scope:** `RECEIVE_BOOT_COMPLETED` receiver; re-register via the RC-5 scheduler; launch-time re-registration remains.
**Out of scope:** Notification preferences UI.
**Technical notes:** Reuses **Flow: Reminder Scheduling** (RC-5); deterministic ids make it idempotent. Declare only the boot-completed permission.
**Definition of done:** As standard.
**Dependencies:** RC-5.

---

### Epic: `insights`

---

**Title:** [IN-1] Home dashboard with balance and period totals
**Epic:** `insights`
**Problem / context:** §5.8. Module walking skeleton: a home dashboard with greeting, total balance, and current-period income, expenses, and net cash flow.
**User story:** As the primary user, I want a home screen that shows where I stand so that I get a quick financial picture.
**Acceptance criteria:**
- *Given* a profile, *when* Home opens, *then* it greets the user by username.
- *Given* accounts and transactions, *when* Home loads, *then* it shows total balance (active accounts) and the current period's income, expenses, and net.
- *Given* transfers and adjustments, *when* totals compute, *then* they are excluded from income and expenses.
- *Given* no data, *when* Home loads, *then* it shows zeros without error and updates immediately after a new transaction.
**In scope:** Dashboard screen; aggregate queries (SQL); current period via `PeriodResolver`; reactive updates.
**Out of scope:** Budget status (IN-2), charts (IN-3, IN-4), savings rate/projection (IN-5), insights (IN-6).
**Technical notes:** Aggregate in SQL, never in Dart loops. Index support from TX-1. The ≤2 s render at 50,000 rows is verified in RL-3.
**Definition of done:** As standard.
**Dependencies:** OB-1, AC-1, TX-1.

---

**Title:** [IN-2] Budget status on the dashboard
**Epic:** `insights` · **Also touches:** `budgets`
**Problem / context:** §5.8: the home dashboard shows budget status.
**User story:** As the primary user, I want to see my budget health on Home so that I know where I'm close to limits.
**Acceptance criteria:**
- *Given* budgets exist, *when* Home loads, *then* it shows the overall budget (if any) or the budgets nearest or over their limit, with % consumed.
- *Given* a budget is exceeded, *when* shown, *then* it is visibly flagged.
- *Given* no budgets, *when* Home loads, *then* a prompt to create one appears.
- *Given* a tap, *when* on a budget row, *then* the budget detail opens.
**In scope:** Dashboard budget card reusing BG-1 progress queries.
**Out of scope:** New budget logic.
**Technical notes:** Reuse BG-1/BG-5 effective-limit logic; no duplicate calculation.
**Definition of done:** As standard.
**Dependencies:** IN-1, BG-1.

---

**Title:** [IN-3] Spending by category chart and ranked list
**Epic:** `insights`
**Problem / context:** §5.8: spending by category (donut and ranked list) across selectable periods.
**User story:** As the primary user, I want to see which categories take my money so that I can cut where it matters.
**Acceptance criteria:**
- *Given* a selected period (this/last month, week, custom range), *when* the screen loads, *then* a donut and ranked list show expense totals per category (splits counted by category).
- *Given* a tap on a category, *when* selected, *then* the transaction list opens filtered to it and the period.
- *Given* no expenses, *when* viewed, *then* an empty state shows.
- *Given* the period changes, *when* selected, *then* the chart updates.
**In scope:** Period selector; donut + ranked list (fl_chart); drill-down via `TransactionQuery`.
**Out of scope:** Trend chart (IN-4).
**Technical notes:** SQL group-by over `txn` + `txn_split`; excludes transfers and adjustments.
**Definition of done:** As standard.
**Dependencies:** IN-1, TX-3.

---

**Title:** [IN-4] Income-vs-expense trend chart
**Epic:** `insights`
**Problem / context:** §5.8: income-vs-expense trends (bar/line) across selectable periods.
**User story:** As the primary user, I want to see income and expenses over time so that I can spot trends.
**Acceptance criteria:**
- *Given* a range (last 6 months / 12 months / weeks), *when* selected, *then* a bar chart shows income vs expense per bucket.
- *Given* the user toggles bar/line, *when* toggled, *then* the same data renders in that form.
- *Given* months with no data, *when* rendered, *then* they show as zero, not gaps.
- *Given* month start day is customized (ST-3), *when* bucketing, *then* buckets follow it.
**In scope:** Trend screen; SQL bucketing via `PeriodResolver`; chart toggle.
**Out of scope:** Forecasting.
**Technical notes:** One grouped query per render. Reused by RP-9.
**Definition of done:** As standard.
**Dependencies:** IN-1.

---

**Title:** [IN-5] Savings rate and month-end projection
**Epic:** `insights`
**Problem / context:** §5.8: savings rate (net ÷ income) with previous-period comparison, and month-end spending projection from average daily spend.
**User story:** As the primary user, I want my savings rate and projected month-end spending so that I can adjust before the period ends.
**Acceptance criteria:**
- *Given* income > 0, *when* viewed, *then* it shows savings rate = (income − expenses) ÷ income and its change versus the previous period.
- *Given* income = 0, *when* viewed, *then* it shows "—" instead of a number.
- *Given* the current period in progress, *when* viewed, *then* projected spend = average daily spend to date × days in period.
- *Given* a finished (past) period, *when* viewed, *then* the projection is hidden.
**In scope:** Calculation functions (unit-tested); dashboard cards.
**Out of scope:** Per-category projection text (IN-6).
**Technical notes:** The projection function is reused by IN-6 for budget overrun amounts.
**Definition of done:** As standard.
**Dependencies:** IN-1.

---

**Title:** [IN-6] Rule-based plain-language insights
**Epic:** `insights`
**Problem / context:** §5.8: plain-language insights from rule-based calculations on local data (no AI/ML).
**User story:** As the primary user, I want readable insights like "Food is 25% higher than last month" so that I understand my habits at a glance.
**Acceptance criteria:**
- *Given* a category's spend changes ≥20% (and above a minimum amount) versus the prior period, *when* the dashboard loads, *then* an insight states the percentage change.
- *Given* a budget projected to exceed its limit, *when* the dashboard loads, *then* an insight states the projected overrun in ₱.
- *Given* many insights, *when* shown, *then* the top 3 by significance appear.
- *Given* the same data, *when* evaluated twice, *then* identical insights result.
**In scope:** `InsightRule` interface with two rules; ranking; dashboard insights card; localized templates.
**Out of scope:** AI/ML or free-text insights.
**Technical notes:** Rules are pure functions over aggregates (reuse IN-3 and IN-5); thresholds are constants in config.
**Definition of done:** As standard.
**Dependencies:** IN-3, IN-5, BG-1.

---

### Epic: `reports-export`

---

**Title:** [RP-1] Transaction Register report with CSV export (report framework)
**Epic:** `reports-export`
**Problem / context:** §5.10 and §IX. Module walking skeleton: the report framework plus the first report and the first export format, so a user can already keep a copy.
**User story:** As the primary user, I want to view the Transaction Register and export it as CSV so that I can keep a copy outside the app.
**Acceptance criteria:**
- *Given* the Reports screen, *when* the user picks Transaction Register and filters by period, account, and category, *then* a chronological list shows date, account, category, payee, amount, tags, and notes.
- *Given* the user taps Export CSV, *when* confirmed, *then* the file is saved via the Storage Access Framework (or shared via the share sheet) only after that user action.
- *Given* the export screen, *when* shown, *then* it states exports are read-only copies that cannot be loaded back into the app.
- *Given* the CSV, *when* opened, *then* its header block shows the username and report title, followed by the data table.
**In scope:** `ReportDefinition → ReportData → Exporter` interfaces; filter UI; register report; `CsvExporter`; SAF save + share sheet behind an interface; export screen note.
**Out of scope:** JSON/XLSX/PDF (RP-2..4), other reports (RP-5..11).
**Technical notes:** Reuses `TransactionQuery` (TX-3). No network, no logging of report content. CSV metadata rows plus table are specified in RL-6.
**Definition of done:** As standard.
**Dependencies:** TX-1, AC-1.

---

**Title:** [RP-2] JSON export
**Epic:** `reports-export`
**Problem / context:** §5.10: export reports and raw data as JSON with the username in the header.
**User story:** As the primary user, I want a JSON copy of my data so that I can keep it in an open format.
**Acceptance criteria:**
- *Given* any available report, *when* the user taps Export JSON, *then* a valid JSON file is saved/shared via user action.
- *Given* the file, *when* parsed, *then* it contains `meta` (app, report, username, generated_at, filters) and `data`.
- *Given* amounts, *when* exported, *then* they are given in centavos and as formatted PHP.
- *Given* a large dataset (50,000 rows), *when* exporting, *then* it completes without out-of-memory by streaming.
**In scope:** `JsonExporter`; the sample structure for the Register report.
**Out of scope:** Raw full-database dump beyond defined reports.
**Technical notes:** Field names and schema are fixed in RL-6 (export specification).
**Definition of done:** As standard.
**Dependencies:** RP-1.

---

**Title:** [RP-3] Excel (.xlsx) export
**Epic:** `reports-export`
**Problem / context:** §5.10: export in Excel with the username in the header.
**User story:** As the primary user, I want an Excel copy so that I can analyze data in a spreadsheet.
**Acceptance criteria:**
- *Given* any available report, *when* the user taps Export Excel, *then* a valid .xlsx file is saved/shared via user action.
- *Given* the file, *when* opened, *then* the header shows the username and title, and columns are typed (dates as dates, amounts as numbers).
- *Given* a large dataset, *when* exporting, *then* it completes without freezing the UI (run off the main isolate).
- *Given* an empty report, *when* exported, *then* headers appear with no rows.
**In scope:** `XlsxExporter` using the `excel` package; isolate execution.
**Out of scope:** Charts inside the workbook.
**Technical notes:** Plugs into the RP-1 framework; no report-specific code.
**Definition of done:** As standard.
**Dependencies:** RP-1.

---

**Title:** [RP-4] PDF export
**Epic:** `reports-export`
**Problem / context:** §5.10: export in PDF with the username in the header.
**User story:** As the primary user, I want a printable PDF so that I can share or archive a report.
**Acceptance criteria:**
- *Given* any available report, *when* the user taps Export PDF, *then* a PDF is saved/shared via user action.
- *Given* the PDF, *when* opened, *then* every page header shows the username, report title, and period, with page numbers.
- *Given* a report longer than one page, *when* exported, *then* it paginates with repeated table headers.
- *Given* peso amounts, *when* rendered, *then* the ₱ glyph displays correctly (bundled font).
**In scope:** `PdfExporter` (pdf package) with a bundled font; multi-page tables.
**Out of scope:** Charts in PDFs.
**Technical notes:** Plugs into the RP-1 framework. Run off the main isolate; page-size tuning for 50,000 rows is checked in RL-3.
**Definition of done:** As standard.
**Dependencies:** RP-1.

---

**Title:** [RP-5] Income and Expense Statement
**Epic:** `reports-export`
**Problem / context:** §IX: total income, expenses by category, and net cash flow for a period.
**User story:** As the primary user, I want an income and expense statement so that I see my cash flow for a period.
**Acceptance criteria:**
- *Given* a period/account/category filter, *when* the report opens, *then* it shows total income, expenses by category (splits counted by category), and net cash flow.
- *Given* transfers and adjustments, *when* totals compute, *then* they are excluded.
- *Given* the report, *when* compared to the dashboard for the same period, *then* totals match.
- *Given* Export CSV/JSON/XLSX/PDF, *when* tapped, *then* each produces a valid file.
**In scope:** Report definition + screen; all four formats via the RP-1..4 exporters.
**Out of scope:** Charts.
**Technical notes:** Shares aggregation queries with IN-1/IN-3.
**Definition of done:** As standard.
**Dependencies:** RP-1, RP-2, RP-3, RP-4.

---

**Title:** [RP-6] Budget vs. Actual Report
**Epic:** `reports-export` · **Also touches:** `budgets`
**Problem / context:** §IX: budgeted vs. spent, variance, and % used per category, with exceeded budgets flagged.
**User story:** As the primary user, I want to compare budgets to actual spending so that I see where I overspent.
**Acceptance criteria:**
- *Given* a period filter, *when* the report opens, *then* each budget shows budgeted (effective limit), spent, variance, and % used.
- *Given* a budget with spent > limit, *when* shown, *then* it is flagged "Exceeded" in the screen and in every export format.
- *Given* no budgets, *when* opened, *then* an empty state shows.
- *Given* Export CSV/JSON/XLSX/PDF, *when* tapped, *then* each produces a valid file.
**In scope:** Report definition + screen; four formats.
**Out of scope:** Budget editing.
**Technical notes:** Reuses BG-1/BG-5 progress logic.
**Definition of done:** As standard.
**Dependencies:** RP-1, RP-2, RP-3, RP-4, BG-5.

---

**Title:** [RP-7] Savings Goal Progress Report
**Epic:** `reports-export` · **Also touches:** `goals`
**Problem / context:** §IX: target, current balance, % achieved, contribution history, and projected completion date.
**User story:** As the primary user, I want a goal progress report so that I see how close I am and when I'll finish.
**Acceptance criteria:**
- *Given* goals, *when* the report opens, *then* each shows target, current balance, % achieved, and contribution history.
- *Given* a goal with contributions, *when* shown, *then* the projected completion date uses the average contribution rate; with no contributions it shows "—".
- *Given* an Achieved goal, *when* shown, *then* it is marked Achieved.
- *Given* Export CSV/JSON/XLSX/PDF, *when* tapped, *then* each produces a valid file.
**In scope:** Report definition + screen; projection function (unit-tested); four formats.
**Out of scope:** Goal editing.
**Technical notes:** Reuses GL-2 balances.
**Definition of done:** As standard.
**Dependencies:** RP-1, RP-2, RP-3, RP-4, GL-5.

---

**Title:** [RP-8] Account Balance Summary
**Epic:** `reports-export` · **Also touches:** `accounts`
**Problem / context:** §IX: opening balance, inflows, outflows, adjustments, and closing balance per account.
**User story:** As the primary user, I want a per-account balance summary so that I can verify each account.
**Acceptance criteria:**
- *Given* a period, *when* the report opens, *then* each account shows opening, inflows, outflows, adjustments, and closing balance.
- *Given* the amounts, *when* computed, *then* closing = opening + inflows − outflows ± adjustments, matching the account's derived balance.
- *Given* transfers, *when* summarized, *then* they appear as inflow/outflow on their respective accounts (not as income/expense).
- *Given* Export CSV/JSON/XLSX/PDF, *when* tapped, *then* each produces a valid file.
**In scope:** Report definition + screen; four formats.
**Out of scope:** Cross-account totals beyond a footer total.
**Technical notes:** "Opening" for a mid-history period = opening balance + all prior movement.
**Definition of done:** As standard.
**Dependencies:** RP-1, RP-2, RP-3, RP-4, AC-4, TX-5.

---

**Title:** [RP-9] Spending Trend and Category Analysis Report
**Epic:** `reports-export`
**Problem / context:** §IX: month-over-month comparisons and top spending categories.
**User story:** As the primary user, I want month-over-month spending analysis so that I can see how my habits change.
**Acceptance criteria:**
- *Given* a period range, *when* the report opens, *then* it shows month-over-month totals with percentage change and the top spending categories.
- *Given* only one month of data, *when* shown, *then* comparison columns show "—".
- *Given* filters by account and category, *when* applied, *then* results respect them.
- *Given* Export CSV/JSON/XLSX/PDF, *when* tapped, *then* each produces a valid file.
**In scope:** Report definition + screen; four formats.
**Out of scope:** Charts.
**Technical notes:** Reuses IN-3/IN-4 queries.
**Definition of done:** As standard.
**Dependencies:** RP-1, RP-2, RP-3, RP-4, IN-4.

---

**Title:** [RP-10] Recurring and Upcoming Bills Report
**Epic:** `reports-export` · **Also touches:** `recurring`
**Problem / context:** §IX: scheduled items due in the next 30 days.
**User story:** As the primary user, I want to see what's due soon so that I can prepare funds.
**Acceptance criteria:**
- *Given* active schedules, *when* the report opens, *then* it lists occurrences due in the next 30 days with date, payee/name, amount, and account.
- *Given* skipped occurrences and ended schedules, *when* listed, *then* they are excluded.
- *Given* a schedule with a reminder, *when* shown, *then* the reminder day is displayed.
- *Given* Export CSV/JSON/XLSX/PDF, *when* tapped, *then* each produces a valid file.
**In scope:** Report definition + screen; four formats.
**Out of scope:** Editing from the report.
**Technical notes:** Uses `RecurrenceCalculator` (RC-1) and `recurring_exception` (RC-4).
**Definition of done:** As standard.
**Dependencies:** RP-1, RP-2, RP-3, RP-4, RC-4.

---

**Title:** [RP-11] System Audit Trail Report
**Epic:** `reports-export` · **Also touches:** `foundation`
**Problem / context:** §5.11 and §IX: view and export the audit log with timestamp, action, entity, old/new values.
**User story:** As the primary user, I want to export the audit trail so that I can keep a record of all changes.
**Acceptance criteria:**
- *Given* a date filter, *when* the report opens, *then* it lists entries with timestamp, action, entity, and old/new values.
- *Given* the export screen, *when* shown, *then* there is no way to edit or delete entries.
- *Given* Export CSV/JSON/XLSX/PDF, *when* tapped, *then* each produces a valid file.
- *Given* the audit data, *when* exported, *then* it contains no PINs or secrets.
**In scope:** Report definition + screen; four formats.
**Out of scope:** The in-app audit viewer (ST-5).
**Technical notes:** Read-only over `audit_log` (FD-2); paginate/stream large logs.
**Definition of done:** As standard.
**Dependencies:** RP-1, RP-2, RP-3, RP-4, FD-2.

---

### Epic: `settings-data`

---

**Title:** [ST-1] Settings shell and change username
**Epic:** `settings-data`
**Problem / context:** §5.1/§5.11: the username can be changed at any time in Settings.
**User story:** As the primary user, I want to change my username so that greetings and report headers use the name I prefer.
**Acceptance criteria:**
- *Given* Settings, *when* opened, *then* it lists sections (Profile, Appearance, Security, Notifications, Data, About).
- *Given* a new valid username (2–30 characters), *when* saved, *then* the greeting and report headers use it and the audit records old and new values.
- *Given* an invalid username, *when* saved, *then* it is rejected with a message.
- *Given* unsaved changes, *when* leaving, *then* the user is warned.
**In scope:** Settings screen shell; username edit; audit.
**Out of scope:** Other settings (ST-2..ST-4, OB-3..6).
**Technical notes:** Via **Flow: Mutation Pipeline**; section placeholders are filled by later tickets.
**Definition of done:** As standard.
**Dependencies:** FD-2, OB-1.

---

**Title:** [ST-2] Theme, date/number format, and first day of week
**Epic:** `settings-data`
**Problem / context:** §5.11: settings for date/number format, first day of week, and theme (light/dark).
**User story:** As the primary user, I want to personalize appearance and formats so that the app reads the way I prefer.
**Acceptance criteria:**
- *Given* the theme setting (system/light/dark), *when* changed, *then* the app applies it immediately.
- *Given* a date format and number format (separator style), *when* changed, *then* all screens and exports use them.
- *Given* first day of week, *when* changed, *then* weekly views and weekly budgets use it.
- *Given* any change, *when* saved, *then* it is audited and persists across restarts.
**In scope:** `app_setting` typed accessors; settings UI; app-wide formatter wiring.
**Out of scope:** Month start day (ST-3), language.
**Technical notes:** Currency stays PHP (₱) and is not configurable. `PeriodResolver` reads `first_day_of_week` (consumed in BG-2).
**Definition of done:** As standard.
**Dependencies:** ST-1, FD-4.

---

**Title:** [ST-3] Month start day (payday cycle)
**Epic:** `settings-data` · **Also touches:** `budgets`, `insights`
**Problem / context:** §5.11: configurable month start day (e.g., payday cycle).
**User story:** As the primary user, I want my "month" to start on payday so that budgets and totals match my cycle.
**Acceptance criteria:**
- *Given* a month start day (1–28), *when* set to 15, *then* the "current month" on Home and new monthly budgets span the 15th to the 14th.
- *Given* existing budgets, *when* the setting changes, *then* their stored periods are unchanged.
- *Given* the setting changes, *when* saved, *then* it is audited.
- *Given* an invalid day (29–31), *when* entered, *then* it is not selectable.
**In scope:** Setting UI; `PeriodResolver` month-start support; dashboard/trend bucketing follow it.
**Out of scope:** Re-periodizing historical budgets.
**Technical notes:** Budgets hold explicit `period_start`/`period_end` (PRD decision 7), so only new periods are affected.
**Definition of done:** As standard.
**Dependencies:** ST-2, BG-1.

---

**Title:** [ST-4] Notification preferences
**Epic:** `settings-data`
**Problem / context:** §5.11: notification preferences.
**User story:** As the primary user, I want to control which notifications I receive so that alerts stay useful.
**Acceptance criteria:**
- *Given* toggles for budget alerts, bill reminders, and goal achieved, *when* switched off, *then* that type no longer fires.
- *Given* the default reminder lead time setting (1–7 days), *when* changed, *then* new schedules default to it.
- *Given* bill reminders are switched off, *when* applied, *then* pending reminders are cancelled; switched on re-registers them.
- *Given* OS notification permission is denied, *when* viewing, *then* an explanation and a shortcut to system settings appear.
**In scope:** Preferences UI; `NotificationService` gating by preference; reminder re-registration hook.
**Out of scope:** Per-budget thresholds (BG-3).
**Technical notes:** Preference checks live in `NotificationService`, not at call sites; reuse **Flow: Reminder Scheduling** (RC-5).
**Definition of done:** As standard.
**Dependencies:** BG-3, RC-5, GL-5.

---

**Title:** [ST-5] Audit log viewer
**Epic:** `settings-data` · **Also touches:** `foundation`
**Problem / context:** §5.11: the user can view the audit log but cannot modify or delete entries.
**User story:** As the primary user, I want to browse the audit log so that I can see what changed and when.
**Acceptance criteria:**
- *Given* the viewer, *when* opened, *then* entries show newest first with timestamp, action, and entity, paginated.
- *Given* an entry, *when* opened, *then* old and new values display readably.
- *Given* filters (entity type, date range), *when* applied, *then* results narrow.
- *Given* the viewer, *when* inspected, *then* there is no edit or delete control, and the DB triggers still block changes.
**In scope:** Read-only viewer, filters, detail view, an export shortcut to RP-11.
**Out of scope:** Pruning or retention controls (the log is kept until erase).
**Technical notes:** Keyset pagination over `audit_log`; secrets are never present (FD-2 redaction).
**Definition of done:** As standard.
**Dependencies:** FD-2, ST-1.

---

**Title:** [ST-6] Erase all data with double confirmation
**Epic:** `settings-data` · **Also touches:** `foundation`
**Problem / context:** §5.11: permanently erase all data with a double confirmation (typed username plus confirmation prompt).
**User story:** As the primary user, I want to wipe everything so that no financial data remains on my device.
**Acceptance criteria:**
- *Given* Settings → Data → Erase, *when* opened, *then* it states what will be erased and that exported files are not.
- *Given* the user types a username that doesn't match, *when* confirming, *then* the action is blocked.
- *Given* a matching username and a second confirmation prompt, *when* confirmed, *then* all data, the key, settings, jobs, and notifications are erased and the app returns to onboarding.
- *Given* erase completes, *when* inspected, *then* no database file or key remains.
**In scope:** Erase UI and double confirmation; call `EraseAllService` (FD-5).
**Out of scope:** Selective erase.
**Technical notes:** **Flow: Erase & Reset** (FD-5). Irreversible, so no undo; the audit log is erased with everything else.
**Definition of done:** As standard.
**Dependencies:** FD-5, OB-1, ST-1.

---

**Title:** [ST-7] Diagnostics screen and database-size warning
**Epic:** `settings-data`
**Problem / context:** §5.11 diagnostics (no financial content); §VII warn at 500 MB.
**User story:** As the primary user, I want basic diagnostics so that I can report issues and watch storage.
**Acceptance criteria:**
- *Given* Diagnostics, *when* opened, *then* it shows app version, schema version, and database size, and nothing financial.
- *Given* the DB reaches 500 MB, *when* Settings opens, *then* a warning appears.
- *Given* the screen, *when* inspected, *then* the username does not appear.
- *Given* copy-to-clipboard, *when* tapped, *then* only the diagnostics text is copied.
**In scope:** Diagnostics screen; size check; warning banner.
**Out of scope:** Crash reporting (excluded).
**Technical notes:** Size read from the file system; the threshold is a constant.
**Definition of done:** As standard.
**Dependencies:** ST-1, FD-3.

---

**Title:** [ST-8] Persistent "data only on this device" reminder with export shortcut
**Epic:** `settings-data`
**Problem / context:** §5.9: a persistent Settings reminder that data exists only on this device, with a shortcut to export reports.
**User story:** As the primary user, I want a standing reminder and a quick route to export so that I understand the risk and can keep a copy.
**Acceptance criteria:**
- *Given* Settings, *when* opened, *then* a persistent card states data is only on this device and lost on uninstall, data clear, or device loss.
- *Given* the card, *when* the shortcut is tapped, *then* the Reports/Export screen opens.
- *Given* the card, *when* viewed, *then* it cannot be dismissed permanently.
- *Given* the text, *when* reviewed, *then* it matches the wording on the onboarding notice and Play listing.
**In scope:** Reminder card; shortcut.
**Out of scope:** Backup features (excluded by TOR).
**Technical notes:** Shared string resource with OB-1 and RL-5 so the wording stays consistent.
**Definition of done:** As standard.
**Dependencies:** ST-1, RP-1.

---

### Epic: `release`

---

**Title:** [RL-1] Release-hardening checks (manifest, SDKs, logs, dependencies)
**Epic:** `release`
**Problem / context:** §VII and §XI: no INTERNET permission, backup disabled, no data-collecting SDKs, no financial data in logs, dependency scan.
**User story:** As the primary user, I want the app's privacy promises verified automatically so that they cannot silently regress.
**Acceptance criteria:**
- *Given* CI, *when* the merged release manifest is checked, *then* the build fails if INTERNET is present or backup/data-extraction is enabled.
- *Given* the dependency tree, *when* scanned, *then* the build fails on ads/analytics/crash-reporting packages, incompatible licenses, or known critical vulnerabilities.
- *Given* tests, *when* the app runs critical flows, *then* captured logs contain no username or amounts.
- *Given* a report, *when* CI finishes, *then* the results are attached as an artifact.
**In scope:** CI scripts and tests; allow/deny lists.
**Out of scope:** Runtime code changes.
**Technical notes:** Complements FD-1 manifest setup. Only the boot-completed and notification-related permissions are allowed beyond defaults; keep an allow-list.
**Definition of done:** As standard.
**Dependencies:** RC-6, FD-1.

---

**Title:** [RL-2] Accessibility pass (TalkBack, font scaling)
**Epic:** `release`
**Problem / context:** §VII: dynamic font scaling and TalkBack support.
**User story:** As the primary user, I want the app usable with screen readers and large text so that it works for my needs.
**Acceptance criteria:**
- *Given* TalkBack on, *when* the core flows (add transaction, budgets, goals, dashboard) are used, *then* every control has a meaningful label and logical focus order.
- *Given* font scale up to 200%, *when* viewing those screens, *then* no text is clipped or overlapped.
- *Given* charts, *when* read by TalkBack, *then* a text summary is exposed.
- *Given* color-only cues (e.g. exceeded budget), *when* shown, *then* a text/icon cue accompanies them.
**In scope:** Semantics labels; layout fixes; widget tests for large font.
**Out of scope:** Translations.
**Technical notes:** Add a golden/widget test at 2.0 text scale per core screen.
**Definition of done:** As standard.
**Dependencies:** IN-6, TX-7, GL-5, OB-6.

---

**Title:** [RL-3] Performance, scale, and crash-safety suite
**Epic:** `release`
**Problem / context:** §VII targets: cold start ≤3 s, save ≤300 ms, ≥50,000 transactions, search ≤1 s, dashboard ≤2 s; no loss on crash.
**User story:** As the primary user, I want the app to stay fast and safe with years of data so that it never becomes a burden.
**Acceptance criteria:**
- *Given* a 50,000-row synthetic dataset, *when* benchmarks run on a mid-range device profile, *then* cold start ≤3 s, save ≤300 ms, any filter ≤1 s, and dashboard ≤2 s.
- *Given* the app is force-killed during writes (looped test), *when* relaunched, *then* no partial or corrupt rows exist and the integrity check passes.
- *Given* a benchmark regresses past a target, *when* CI runs, *then* it fails.
- *Given* the dataset, *when* generated, *then* it is entirely synthetic.
**In scope:** Synthetic generator; benchmark harness; kill-test; CI thresholds.
**Out of scope:** Optimizations (raised as follow-up fixes against the owning tickets).
**Technical notes:** Uses real-device or emulator profiles; records results for the acceptance report (RL-7).
**Definition of done:** As standard.
**Dependencies:** TX-4, IN-6, RC-3.

---

**Title:** [RL-4] Signed AAB/APK release pipeline
**Epic:** `release`
**Problem / context:** §VII and §X: signed AAB for Google Play and signed APK for testing; keystore turnover.
**User story:** As the developer, I want a repeatable signed build so that I can publish and update the app safely.
**Acceptance criteria:**
- *Given* a tagged release, *when* the pipeline runs, *then* it produces a signed AAB and a signed APK with the correct versionCode/versionName.
- *Given* the signing keystore, *when* documented, *then* storage and backup instructions exist, noting that losing it blocks future updates.
- *Given* the build, *when* inspected, *then* the target SDK meets current Google Play requirements and minSdk is 26.
- *Given* secrets, *when* reviewed, *then* none are committed to the repository.
**In scope:** Signing config; build script; version bump; keystore handling guide.
**Out of scope:** Play Console submission (RL-5).
**Technical notes:** Enable Play App Signing; keep the upload key offline. Build is reproducible from a clean checkout.
**Definition of done:** As standard.
**Dependencies:** RL-1.

---

**Title:** [RL-5] Google Play release package
**Epic:** `release`
**Problem / context:** §X/§XI: a minimal store listing, privacy policy, Data Safety declaration, and content rating via the developer's existing account.
**User story:** As the developer, I want the Play listing assets ready so that I can publish without blockers.
**Acceptance criteria:**
- *Given* the listing, *when* reviewed, *then* it includes the app icon, short and full descriptions, a support email, and the statement that data cannot be recovered after uninstall, data clearing, or device loss.
- *Given* the privacy policy, *when* published at a public URL, *then* it states no personal or financial data is collected, transmitted, or shared and references RA 10173.
- *Given* the Data Safety form, *when* completed, *then* it declares no data collected or shared.
- *Given* the content-rating questionnaire, *when* completed, *then* the rating is recorded.
**In scope:** Listing text, icon, privacy policy text, Data Safety answers, content-rating answers.
**Out of scope:** Marketing, screenshots beyond Play minimums.
**Technical notes:** Reuse the data-loss wording from OB-1/ST-8. Package name `com.ronnie.pennywise` is permanent once published.
**Definition of done:** As standard.
**Dependencies:** RL-4, ST-8.

---

**Title:** [RL-6] Technical documentation and export specifications
**Epic:** `release`
**Problem / context:** §VIII/§X: data dictionary, schema documentation, export file specifications with field mappings, sample JSON, architecture, and build/release guide.
**User story:** As the developer, I want complete technical docs so that the project can be maintained and handed over.
**Acceptance criteria:**
- *Given* the repo, *when* docs are reviewed, *then* an architecture overview, schema documentation, and data dictionary exist and match the current migrations.
- *Given* each export format and report, *when* documented, *then* field mappings and a sample JSON structure are included.
- *Given* the build/release guide, *when* followed on a clean machine, *then* it produces release builds (including keystore handling and battery-optimization notes for background work).
- *Given* a schema change, *when* it merges, *then* the docs are updated in the same PR.
**In scope:** Markdown docs in `/docs`; generated schema dump check in CI.
**Out of scope:** User-facing guide (RL-7).
**Technical notes:** Generate the schema doc from the Drift schema dump to avoid drift.
**Definition of done:** As standard.
**Dependencies:** RP-11, RL-4.

---

**Title:** [RL-7] Test documentation, user guide, and assumptions sweep
**Epic:** `release`
**Problem / context:** §X: test plan, test cases, acceptance report with a device/Android-version matrix; user guide; Annex B calls for a final verification of `[ASSUMED]` items.
**User story:** As the developer, I want test evidence, a user guide, and verified assumptions so that I can accept and release with confidence.
**Acceptance criteria:**
- *Given* the test plan, *when* executed, *then* the acceptance report covers every ticket's criteria across a matrix (Android 8, 10, 13, 14+ on at least one device/emulator each).
- *Given* the user guide, *when* reviewed, *then* it covers onboarding, recording, budgets, goals, recurring, reports/export, app lock, and the no-backup warning in plain language.
- *Given* Annex A, *when* swept, *then* each `[ASSUMED]` item is marked confirmed or changed, and changes are raised as follow-up tickets.
- *Given* the results, *when* complete, *then* all critical and major defects are closed or documented.
**In scope:** Test plan/cases/report; user guide; assumptions checklist.
**Out of scope:** Feature changes (follow-up tickets).
**Technical notes:** Include RL-3 results, RL-1 reports, and a manual reminder/reboot test on a real device.
**Definition of done:** As standard.
**Dependencies:** RL-2, RL-3, RL-5, RL-6.

---

*End of TICKETS.md.*
