# Penny Wise phone test plan

Run this on a real Android phone. Everything here is something the automated tests cannot prove: the real Keystore, notifications, fingerprint, the file picker, background work and how it feels in the hand.

Use **made-up data only**. Do not enter real finances while testing.

## How to install

Connect the phone with USB debugging on and run, in `apps/mobile`:

```bash
flutter run --release
```

(Release mode shows real speed. `flutter run` without `--release` is slower and only for debugging.) Or install a signed APK from the release workflow.

## Test devices

Cover at least these. One phone can cover several rows if you can borrow or use an emulator.

| Android | Why it matters |
|---|---|
| 8.0 or 9 | Oldest supported version. No runtime notification permission, older fingerprint prompt |
| 10 | Common baseline |
| 13 | First version that asks for notification permission |
| 14 or newer | Newest background and alarm rules |

Record the phone, Android version and result for each test in the table at the end.

---

## A. First run and daily use

| # | Steps | Expected |
|---|---|---|
| A1 | Install, open the app. | A welcome screen asks only for a username. No email, password or login. |
| A2 | Enter `A` and tap Get started. Then enter 31 characters. | A message says to use 2 to 30 characters. The field stops at 30. |
| A3 | Enter `Alex`, continue. | A notice says data is stored only on this phone and is lost on uninstall, clearing data or losing the phone, and that exports are the only copy. You must tap "I understand". |
| A4 | Create the first wallet: `Wallet`, Cash, starting balance `1000`. Keep starter categories on. Finish. | You land on Home. It greets `Alex` and shows a total balance of ₱1,000.00. |
| A5 | Force-stop the app and reopen it. | It opens straight to Home (no welcome screen). |
| A6 | Tap Add transaction, type `25`, tap Save. | Saved. Balance becomes ₱975.00. Expenses for the month show ₱25.00. The Transactions tab lists it under today. |
| A7 | Add an income of `500` in category Salary. | Balance ₱1,475.00. Income this month ₱500.00. |
| A8 | Open the new transaction, change the amount, save. Then delete it. | Balances and totals update at once each time. Delete asks to confirm. |
| A9 | Add a transfer from Wallet to a new Savings wallet. | Both balances change. Income and expense totals do **not** change. |
| A10 | Add the same expense twice within 5 minutes. | The second time asks "save anyway?". It saves only if you confirm. |
| A11 | Split one purchase across two categories. | The amounts must add up to the total, or Save is blocked. |
| A12 | Search and filter the Transactions list (date, category, wallet, amount, tag, payee). | Results narrow as you set filters, and return when you clear them. |

## A2. Wallets, amounts and the tour

| # | Steps | Expected |
|---|---|---|
| A13 | On Home, swipe the row of wallet cards sideways, then tap **Add wallet**. | The cards scroll. The form shows a live card preview with the name, type, color and icon you choose. |
| A14 | Tap the quick start **Maya**, then Save. | A card named Maya appears with its color. Choosing a quick start does not need or ask for anything else. |
| A15 | Create a wallet with 500 and switch on **Leave out of total balance**. | The card is tagged "Not in total". The total on the balance card does not include the 500. Spending from it still lowers its own balance. |
| A16 | Add 200 to the Maya wallet as income. | Maya's card and the total balance both go up by 200. |
| A17 | In any amount field (new wallet, goal target, budget limit, contribution, reconcile, filters) type `2000`. | It shows as `2,000` as you type, and saving keeps the exact amount. Typing `1234567.5` shows `1,234,567.5`, with at most two decimals. Deleting digits keeps the cursor where you are. |
| A18 | In Settings, switch the number format, then type an amount again. | The separators follow the chosen style. |
| A19 | Tap the **?** button at the top of Home. | The guided tour starts from its first step. Skip ends it. |
| A20 | Open Spending by category with two or more categories. | The category rows have space between them and do not touch. |

## B. Budgets and goals

| # | Steps | Expected |
|---|---|---|
| B1 | Create a monthly budget `1000` for Food. Notifications may ask permission: allow. | The budget shows spent ₱0, remaining ₱1,000, 0%. |
| B2 | Add Food expenses totalling `800`. | A notification "near the limit" arrives once, at 80%. The budget shows 80%. |
| B3 | Add another `300` in Food. | An "exceeded" notification arrives once. Remaining shows negative and the budget is flagged with text, not only colour. |
| B4 | Delete the last expense. | Spending drops under the limit; the flag clears. Adding it back warns again. |
| B5 | Home screen. | A budget card shows the budgets nearest their limit, and tapping one opens it. |
| B6 | Create a goal `Trip`, target `5000`, with a target date next year. Contribute `1000`. | 20% achieved, ₱4,000 remaining, and a required monthly saving is shown. |
| B7 | Link a goal to a Savings wallet and contribute from Wallet. | Wallet goes down and Savings up by the same amount. Income and expense totals do not change. |
| B8 | Contribute the rest to reach the target. | The goal shows Achieved and one notification arrives. Withdrawing some returns it to active, with no second notification when re-achieved. |
| B9 | Try to delete the goal's transfer from the Transactions screen. | A message says it belongs to a savings goal. It is not deleted. |

## C. Recurring and reminders

| # | Steps | Expected |
|---|---|---|
| C1 | Create a daily expense `50` starting 3 days ago. Reopen the app. | One entry per day from the start date to today appears, each marked auto-generated. Reopening again adds no duplicates. |
| C2 | Create a monthly bill due the day after tomorrow with a 1-day reminder. | A reminder is scheduled for 9:00 the morning before it is due. If notifications are refused, a banner explains that reminders will not fire. |
| C3 | Wait for that reminder (or set the phone clock forward a day). | The notification arrives around 9:00. |
| C4 | With a reminder pending, restart the phone. Do not open the app. | The reminder still arrives at its time. |
| C5 | Skip one occurrence; edit another; end the schedule. | Skipped is never created, edited uses the new values, ended creates nothing after. Past entries stay. |
| C6 | Create a schedule that is due, close the app completely and leave the phone for a day. | The entry is created by the background job, or at the latest when you open the app. Battery saver may delay it. |
| C7 | In Settings, switch off bill reminders. | Pending reminders are cancelled. Switching on re-creates them. |

## D. Security and privacy

| # | Steps | Expected |
|---|---|---|
| D1 | Settings, Security. Turn on app lock with PIN `1234`. | Lock is on. Closing and reopening the app shows the lock screen before any data. |
| D2 | Enter a wrong PIN, then the right one. | Error for the wrong one, unlock for the right one. |
| D3 | Enter five wrong PINs. | Entry is blocked for 30 seconds with a visible countdown. Force-stopping the app during the wait does not reset it. |
| D4 | Set the auto-lock timeout to 15 seconds. Leave the app idle, or switch away and back after 15 seconds. | It locks. While typing in a note for longer than the timeout it must **not** lock mid-typing. |
| D5 | Turn on fingerprint unlock (needs an enrolled fingerprint). | The lock screen offers fingerprint. Cancel it and the PIN still works. A failed fingerprint does not count toward the five-wrong-PIN limit. |
| D6 | On a phone with no fingerprint enrolled, open the setting. | It is disabled and explains why. |
| D7 | Turn off app lock. | The current PIN is required first. Fingerprint turns off too. |
| D8 | Turn on Privacy Mode. Take a screenshot. Open the recent-apps view. | The screenshot is blocked or blank. The recents thumbnail shows no amounts. Turning it off works at once without restart. |
| D9 | With app lock on, open the app from a notification (for example a budget alert). | The lock screen still appears first. |
| D10 | Open Settings, App info, Permissions (Android settings). | No internet, location, camera, contacts or storage permission is listed. |

## E. Reports and export

| # | Steps | Expected |
|---|---|---|
| E1 | More, Reports, Transaction Register. Export CSV and choose a folder. | The file saves where you chose. A note says exports are read-only copies that cannot be loaded back. |
| E2 | Export the same report as Excel, PDF and JSON; share one with another app. | Each opens in a suitable app. Excel shows typed dates and numbers. The PDF has the username, title and period on every page, page numbers, and a correct ₱ sign. JSON has `meta` and `data`. |
| E3 | Open each of the other reports and export one format each: Income and Expense, Budget vs Actual, Goals, Wallet Balances, Trend, Upcoming Bills, Audit. | Each shows sensible numbers that match the Home screen for the same period. |
| E4 | Open the audit report export. | Lists your changes. It contains no PIN or secret. |
| E5 | Export with the phone in airplane mode. | Works the same. |

## F. Insights

| # | Steps | Expected |
|---|---|---|
| F1 | Home with a few weeks of varied data. | Shows savings rate, a month-end spending projection, and up to 3 plain-language insights (for example "Food is 25% higher than last month"). |
| F2 | Spending screen. | A donut and ranked list by category. Tapping a category opens its transactions for that period. |
| F3 | Trend screen. | Income and expense bars per month, switchable to a line, with empty months at zero. |
| F4 | Change Settings, "Month starts on day" to 15. | The current month on Home and new budgets run from the 15th to the 14th. Existing budgets keep their dates. |

## G. Data control

| # | Steps | Expected |
|---|---|---|
| G1 | Settings, Data. | A card always says data exists only on this phone, with a shortcut to Reports. It cannot be dismissed. |
| G2 | Open the audit log. | Newest changes first. No edit or delete control. Filters work. |
| G3 | Open Diagnostics. | Shows app version, database version and size. No username or amounts. Copy copies only those lines. |
| G4 | Erase all data. Type a wrong name, then the right one, then confirm twice. | Wrong name is blocked. After the right name and confirmation, the app returns to the welcome screen with nothing left. |
| G5 | Uninstall the app and install it again. | A fresh start. Nothing from before is restored. |
| G6 | Back up the phone with Google backup or move to a new phone (if you can). | Penny Wise data is not included. |

## H. Accessibility and speed

| # | Steps | Expected |
|---|---|---|
| H1 | Set the phone's font size and display size to the largest. Go through Home, Add transaction, Budgets, Goals. | No text is cut off or overlapping. Everything can still be reached by scrolling. |
| H2 | Turn on TalkBack and use Add transaction, a budget and Home. | Each control is announced with a clear name. Focus moves in a sensible order. Charts read out a summary. |
| H3 | Cold-start the app on a mid-range phone. | Home appears in about 3 seconds or less. |
| H4 | If you can load a lot of test data, open Transactions and search. | Search results appear in about 1 second, Home in about 2 seconds. |
| H5 | Force-stop the app while saving transactions repeatedly, then reopen. | No half-saved rows, and the app opens normally. |

---

## Results

Copy this table and fill it in per device.

| Device and Android version | Test # | Pass / Fail | Notes |
|---|---|---|---|
| | | | |

Report any failure with the test number, what you saw, and a screenshot. Do not include real financial data in screenshots.

## Known limits to expect, not failures

- Reminders and background work are not exact. Android may delay them by minutes, and battery saving can delay them more.
- Exports cannot be imported back.
- Data cannot be recovered after uninstall or clearing data. This is by design.
- English only and pesos only.
