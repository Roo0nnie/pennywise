# Penny Wise — Domain / Data Model

## Glossary (ubiquitous language — use these names in code and tickets)
- **Profile** — the one local username record (display only, not an identity).
- **Account** — a place money is held: Cash, Bank, E-Wallet, Credit Card, Savings. May be archived.
- **Transaction** (table `txn`) — a dated money movement on one account. Types: `income`, `expense`, `transfer` (two linked legs), `adjustment` (reconciliation). Always carries `flow` = `in` | `out`.
- **Split** — a portion of one transaction assigned to a category. Splits sum exactly to the total.
- **Category** — income or expense bucket with optional **subcategory** (one level). Archivable, reorderable.
- **Tag** — free-form label on transactions, listed with usage counts.
- **Budget** — a limit for one expense category (or overall) over one explicit **period**.
- **Period** — `[start, end]` resolved by `PeriodResolver` (calendar month or custom month-start day, week, or custom range).
- **Goal / Goal entry** — a savings target and its contribution/withdrawal ledger.
- **Recurring schedule / occurrence / exception** — a repeating income or expense rule; one due date; a skipped or edited single occurrence.
- **Reminder** — a local notification scheduled before a recurring item's due date.
- **Audit entry** — an immutable record of a create/update/delete/settings change with old and new values.
- **Mutation** — any write; always executed through the Mutation Pipeline (see FD-2).
- **Permission key** — *reserved convention* `module.submodule.action` (e.g. `transactions.edit.delete`). **Not used in v1**, since there is a single role (PRD decision 1). Tickets name no keys.

## Entities and relationships
```
profile (1)                          app_setting (k/v)           audit_log (append-only)

account ──< txn >── category ──< category (subcategory)
              │  \──< txn_split >── category
              │  \──< txn_tag >── tag
              │  \── transfer_group_id (pairs two txn rows)
              │  \── recurring_schedule_id + recurring_due_date
account ──< goal (linked_account, optional) ──< goal_entry ── (transfer_group_id → txn pair)
category ──< budget (period rows)
account/category ──< recurring_schedule ──< recurring_exception
```

## Core tables (Drift/SQLite, all additive-migration friendly)
| Table | Key columns | Lifecycle notes |
|---|---|---|
| `profile` | id=1, username, created_at | Singleton; username editable (2–30 chars). |
| `app_setting` | key, value | Theme, formats, first_day_of_week, month_start_day, lock settings (non-secret), notification prefs, onboarding_done. |
| `account` | id, name, type, opening_balance_centavos, archived_at | Balance derived. Archive instead of delete if it has transactions. |
| `category` | id, name, kind(income/expense), parent_id, color, icon, sort_order, archived_at | Defaults seeded on user choice. Delete only if unused. |
| `txn` | id, type, flow, amount_centavos(>0), occurred_at, account_id, category_id (null if split/transfer/adjustment), payee, note, transfer_group_id, is_auto_generated, recurring_schedule_id, recurring_due_date, created_at, updated_at | Indexes: occurred_at, account_id, category_id, payee. Unique(recurring_schedule_id, recurring_due_date). |
| `txn_split` | id, txn_id, category_id, amount_centavos | Σ = txn.amount. |
| `tag` / `txn_tag` | tag(id, name unique); txn_tag(txn_id, tag_id) | Usage count = rows in txn_tag. |
| `budget` | id, category_id (null = overall), period_type, period_start, period_end, limit_centavos, warn_pct(80), rollover(bool), rollover_in_centavos, warn_notified_at, exceeded_notified_at | One row per period; copy creates next-period rows. |
| `goal` | id, name, target_centavos, target_date, linked_account_id, achieved_notified_at, archived_at | Status derived: balance ≥ target ⇒ Achieved. |
| `goal_entry` | id, goal_id, kind(contribution/withdrawal), amount_centavos, occurred_at, note, transfer_group_id | Ledger; balance = Σcontrib − Σwithdraw. |
| `recurring_schedule` | id, kind, amount, account_id, category_id, payee, note, frequency, interval_n, start_date, end_date, reminder_days_before, ended_at | Future-only edits. |
| `recurring_exception` | schedule_id, due_date, kind(skip/edit), amount, category_id, note | Unique(schedule_id, due_date). |
| `audit_log` | id, ts, action, entity_type, entity_id, old_json, new_json | UPDATE/DELETE blocked by triggers. Not pruned. Never stores PINs or secrets. |

## Cross-epic ownership risks and rules
| Table | Written by | Rule that resolves it |
|---|---|---|
| `txn` / `txn_split` / `txn_tag` | `transactions` (owner); `accounts` (reconcile), `goals` (linked posting), `recurring` (auto-generation), `categories` (reassign) | **Only `TransactionService` writes these tables.** Other epics call it, and it enforces balance, split, and audit rules. |
| `audit_log` | every epic | Written only via `runMutation` (FD-2) inside the caller's transaction. Never inserted directly. |
| `budget` | `budgets` (owner); `settings` (month start day) | Settings never rewrites budget rows. Existing budgets keep explicit periods. |
| `app_setting` | `settings`, `onboarding-security`, `notifications` prefs | Typed accessors in `SettingsRepository` only. Secrets (PIN hash, lockout) live in secure storage, not here. |
| Notification service | `budgets` (first slice, BG-3), then `goals`, `recurring` | Grows through its first consumer; later epics reuse it. |

## State machines
**Mutation lifecycle (all writes):** `validate → BEGIN → domain write(s) → audit write → COMMIT → emit stream updates → side effects (notifications)`. Any failure before COMMIT = ROLLBACK, nothing saved, error shown. Side effects never run on rollback.

**Goal:** `active ──(balance ≥ target)──► achieved ──(withdrawal below target)──► active`. The achievement notification fires once (`achieved_notified_at`).

**Budget alert level (per budget/period):** `ok ──(≥ warn_pct)──► warned ──(≥100%)──► exceeded`. Falling back below a threshold (edit/delete) resets that flag so it can fire again.

**Recurring occurrence:** `due ──► generated` (auto-generated txn) | `due ──► skipped` (exception). Generation is idempotent on `(schedule_id, due_date)`.

**App lock:** `unlocked ──(inactivity timeout / background)──► locked ──(correct PIN/biometric)──► unlocked`; 5 consecutive failures ⇒ `cooldown` (persisted) ⇒ `locked`. See OB-3.
