# Tipidly data dictionary

Generated from `apps/mobile/drift_schemas` by `dart run tool/schema_doc.dart`. Do not edit by hand.

Amounts are integer centavos (PHP). Instants are UTC epoch milliseconds. Dates without a time are `yyyy-MM-dd` text. Booleans are 0 or 1.

## `profile`

The one local username. Display only, not an identity.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no |  |
| `username` | string | no |  |
| `created_at` | int | no |  |

Primary key: `id`

## `app_setting`

Settings and app bookkeeping as key/value pairs. Secrets are never stored here.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `key` | string | no |  |
| `value` | string | no |  |

Primary key: `key`

## `audit_log`

Append-only record of every change. UPDATE and DELETE are blocked by triggers.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `ts` | int | no |  |
| `action` | string | no |  |
| `entity_type` | string | no |  |
| `entity_id` | string | no |  |
| `old_json` | string | yes |  |
| `new_json` | string | yes |  |

## `account`

A place money is held. The balance is derived, never stored.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `name` | string | no |  |
| `type` | string | no |  |
| `opening_balance_centavos` | int | no |  |
| `archived_at` | int | yes |  |
| `color` | int | yes |  |
| `icon` | string | yes |  |
| `exclude_from_total` | bool | no | CHECK ("exclude_from_total" IN (0, 1)), default const CustomExpression('0') |
| `card_number` | string | yes |  |
| `card_expiry` | string | yes |  |
| `card_cvv` | string | yes |  |
| `card_holder` | string | yes |  |
| `card_brand` | string | yes |  |

## `category`

Income or expense bucket, with one level of subcategories.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `slug` | string | yes | UNIQUE |
| `name` | string | no |  |
| `kind` | string | no |  |
| `parent_id` | int | yes | REFERENCES category (id) |
| `color` | int | no |  |
| `icon` | string | no |  |
| `sort_order` | int | no |  |
| `archived_at` | int | yes |  |

## `txn`

A dated money movement on one account: income, expense, transfer leg or adjustment.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `type` | string | no |  |
| `flow` | string | no |  |
| `amount_centavos` | int | no |  |
| `occurred_at` | int | no |  |
| `account_id` | int | no | REFERENCES account (id) |
| `category_id` | int | yes | REFERENCES category (id) |
| `payee` | string | yes |  |
| `note` | string | yes |  |
| `created_at` | int | no |  |
| `updated_at` | int | no |  |
| `transfer_group_id` | string | yes |  |
| `payee_normalized` | string | yes |  |
| `is_auto_generated` | bool | no | CHECK ("is_auto_generated" IN (0, 1)), default const CustomExpression('0') |
| `recurring_schedule_id` | int | yes |  |
| `recurring_due_date` | string | yes |  |

Indexes:
- `txn_recurring` on `recurring_schedule_id`, `recurring_due_date` (unique)
- `txn_occurred_at` on `occurred_at`
- `txn_account` on `account_id`
- `txn_category` on `category_id`
- `txn_payee` on `payee_normalized`
- `txn_amount` on `amount_centavos`
- `txn_group` on `transfer_group_id`
- `txn_entered` on `account_id`, `created_at`

## `txn_split`

One portion of a transaction assigned to a category. Portions add up to the total.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `txn_id` | int | no | REFERENCES txn (id) |
| `category_id` | int | no | REFERENCES category (id) |
| `amount_centavos` | int | no |  |

Indexes:
- `txn_split_txn` on `txn_id`
- `txn_split_category` on `category_id`

## `tag`

A free-form label. Names are unique regardless of case.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `name` | string | no |  |
| `name_key` | string | no | UNIQUE |

## `txn_tag`

Links transactions to tags.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `txn_id` | int | no | REFERENCES txn (id) |
| `tag_id` | int | no | REFERENCES tag (id) |

Primary key: `txn_id`, `tag_id`

Indexes:
- `txn_tag_tag` on `tag_id`

## `budget`

A spending limit for one category (or all expenses) over one explicit period.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `category_id` | int | yes | REFERENCES category (id) |
| `period_type` | string | no |  |
| `period_start` | string | no |  |
| `period_end` | string | no |  |
| `limit_centavos` | int | no |  |
| `warn_pct` | int | no | default const CustomExpression('80') |
| `rollover` | bool | no | CHECK ("rollover" IN (0, 1)), default const CustomExpression('0') |
| `rollover_in_centavos` | int | no | default const CustomExpression('0') |
| `warn_notified_at` | int | yes |  |
| `exceeded_notified_at` | int | yes |  |

## `goal`

A savings target. Achieved status is derived from its entries.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `name` | string | no |  |
| `target_centavos` | int | no |  |
| `target_date` | string | yes |  |
| `linked_account_id` | int | yes | REFERENCES account (id) |
| `achieved_notified_at` | int | yes |  |
| `archived_at` | int | yes |  |

## `goal_entry`

A contribution to or withdrawal from a goal.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `goal_id` | int | no | REFERENCES goal (id) |
| `kind` | string | no |  |
| `amount_centavos` | int | no |  |
| `occurred_at` | int | no |  |
| `note` | string | yes |  |
| `transfer_group_id` | string | yes |  |

Indexes:
- `goal_entry_goal` on `goal_id`

## `recurring_schedule`

A repeating income or expense rule.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `id` | int | no | PRIMARY KEY AUTOINCREMENT |
| `kind` | string | no |  |
| `amount_centavos` | int | no |  |
| `account_id` | int | no | REFERENCES account (id) |
| `category_id` | int | no | REFERENCES category (id) |
| `payee` | string | yes |  |
| `note` | string | yes |  |
| `frequency` | string | no |  |
| `interval_n` | int | no | default const CustomExpression('1') |
| `start_date` | string | no |  |
| `end_date` | string | yes |  |
| `reminder_days_before` | int | yes |  |
| `ended_at` | int | yes |  |

## `recurring_exception`

Bookkeeping and overrides for single occurrences of a schedule.

| Column | Type | Null | Constraints |
|---|---|---|---|
| `schedule_id` | int | no | REFERENCES recurring_schedule (id) |
| `due_date` | string | no |  |
| `kind` | string | no |  |
| `amount_centavos` | int | yes |  |
| `category_id` | int | yes | REFERENCES category (id) |
| `note` | string | yes |  |

Primary key: `schedule_id`, `due_date`

