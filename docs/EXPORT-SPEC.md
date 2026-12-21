# Export file specification

Every report can be exported as PDF, Excel, CSV or JSON, always by a user action (save with the Android file picker, or share). Exported files are read-only copies and cannot be imported back.

All formats show the username, the report title, the period and the filters. Amounts come from integer centavos and are shown as peso text (`₱1,234.56`); the machine formats also keep the exact number.

## Common structure

| Format | Layout |
|---|---|
| CSV | UTF-8. Rows of metadata (username, title, period, filters), a blank row, the column titles, then the data rows. |
| JSON | `{"meta": {...}, "data": [ {...}, ... ]}`. Rows are written one at a time, so 50,000 rows do not build one big object. |
| Excel | One sheet. Metadata block on top, then a table. Dates are date cells, amounts are numeric cells formatted `#,##0.00` (pesos, so centavos / 100), text is text. |
| PDF | Table that repeats its header on each page. Every page shows the username, report title and period, and "Page n of m". Uses a bundled Roboto font so the ₱ sign prints. |

### JSON `meta`

| Field | Meaning |
|---|---|
| `app` | `Penny Wise` |
| `report` | Report title |
| `username` | The profile's username |
| `generated_at` | UTC time, ISO 8601 |
| `period` | Period text, or null |
| `filters` | Object of the filters used (dates, account, category) |
| `summary` | Object of the header lines shown above the table (label to text) |

### JSON `data` rows

Amount fields are objects: `{"centavos": 123456, "formatted": "₱1,234.56"}`. Dates are ISO 8601 text. A missing value is `null`.

## Reports and their fields

| Report | JSON fields (in column order) |
|---|---|
| Transaction Register | `date`, `account`, `category`, `payee`, `amount`, `tags`, `notes` |
| Income and Expense Statement | `section` (income or expense), `category`, `amount`, `share` |
| Budget vs. Actual | `budget`, `period`, `budgeted`, `spent`, `variance`, `percent_used`, `status` (a budget over its limit is flagged Exceeded) |
| Savings Goal Progress | `goal`, `target`, `balance`, `percent_achieved`, `status`, `target_date`, `projected_completion`, `history` |
| Account Balance Summary | `account`, `opening`, `inflows`, `outflows`, `adjustments`, `closing` |
| Spending Trend and Category Analysis | `section` (months or top categories), `name`, `amount`, `change`, `change_percent` |
| Recurring and Upcoming Bills | `due_date`, `name`, `type`, `amount`, `account`, `reminder` |
| System Audit Trail | `timestamp`, `action`, `entity`, `entity_id`, `old_values`, `new_values` |

Rules that apply to every report:
- Transfers and adjustments are never counted as income or expense.
- Split transactions count under each split's category.
- Reports that hold two tables in one (Income and Expense, Spending Trend) use the `section` column to tell the rows apart.
- Goal `history` is one text cell per goal, one line per entry.
- The audit report never contains PINs or secrets: known secret keys are masked as `***` again at export time.

## Sample (Transaction Register, JSON)

```json
{
  "meta": {
    "app": "Penny Wise",
    "report": "Transaction Register",
    "username": "Alex",
    "generated_at": "2026-12-21T07:30:00.000Z",
    "period": "Dec 1, 2026 – Dec 31, 2026",
    "filters": {},
    "summary": {"Transactions": "2", "Total": "₱1,250.00"}
  },
  "data": [
    {
      "date": "2026-12-20T12:40:00.000",
      "account": "Wallet",
      "category": "Food",
      "payee": "Cafe",
      "amount": {"centavos": 18500, "formatted": "₱185.00"},
      "tags": "lunch",
      "notes": null
    }
  ]
}
```

The exact field names are fixed in `apps/mobile/lib/application/reports/`. A change to them is a change to this document.
