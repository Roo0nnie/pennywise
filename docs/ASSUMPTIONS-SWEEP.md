# Assumptions sweep (RL-7)

The terms of reference listed assumed values in Annex A. For each one, this shows what was built and what still needs your decision. Mark each "confirmed" or "change" and raise a ticket for any change.

| # | Assumption | Built as | Your decision |
|---|---|---|---|
| 1 | Acronym PW | Used only in file names, not shown to users | |
| 2 | iOS later | Android only. Platform code sits behind interfaces | |
| 3 | Username 2 to 30 characters | Yes, spaces trimmed | |
| 4 | App lock optional, off by default; 60 s auto-lock; lockout after 5 wrong PINs; Privacy Mode | Yes. Timeout options: immediate, 15 s, 30 s, 60 s, 5 min. Wait is 30 s, doubling per further five failures, capped at 5 min | |
| 5 | Erase confirmed by typed username plus a prompt | Yes | |
| 6 | No backup, restore or import | Yes. Android backup and device transfer are switched off | |
| 7 | Data-loss notices | Shown at onboarding, in More, in Settings, on the export screen. Play listing and policy say the same | Check the wording suits you |
| 8 | Reset when the database is damaged | Yes: a plain message and Reset, nothing else | |
| 9 | Android Auto Backup disabled | Yes, with data extraction rules for Android 12 and up | |
| 10 | SQLCipher AES-256, key in Keystore | Yes. The app refuses to open if SQLCipher is missing | |
| 11 | No INTERNET permission | Yes in the release build (checked by a test). Debug builds add it only for development | |
| 12 | No ads, analytics or third-party data SDKs | Yes. A test fails if such a package is added | |
| 13 | No CSV import | Yes | |
| 14 | Package name `com.ronnie.pennywise` | Yes. Cannot change after publishing | **Confirm before first upload** |
| 15 | 50,000 transactions, 3 s start, 2 s dashboard | Benchmarked on a PC; needs a phone check (see test plan H3, H4) | |
| 16 | Insights are rule-based, not AI | Yes: two rules, top 3 shown | |
| 17 | Budget alerts at 80% and 100% | Yes. The 80% is editable per budget | |
| 18 | Audit log kept at least 1 year | Kept until you erase the data. Never pruned | |
| 19 | No receipt photos | Yes | |
| 20 | English only, strings externalised | Yes | |
| 21 | Pesos only | Yes | |
| 22 | Android 8.0 and above | Yes (`minSdk 26`) | |
| 23 | Google Play AAB plus signed APK, your existing account | Workflow and guide ready. Needs your keystore secrets | **Needs you** |
| 24 | Minimal store identity | Icon, listing text, policy and answers written. Support email, policy URL, feature graphic and screenshots are yours to supply | **Needs you** |
| 25 | About 80 working days | Not applicable now | |
| 26 | Best-effort support, no warranty | Nothing built | |
| 27 | Philippine Data Privacy Act | The policy text references it. Have it read by someone you trust before publishing | **Check** |
| 28 | Layered architecture with Riverpod | Yes. See `docs/ARCHITECTURE.md` | |
| 29 | Recurring on launch plus WorkManager; reminders rescheduled after restart | Yes. Real-device check in the test plan | |
| 30 | Notification and exact-alarm permissions at run time | Notification permission is requested. Exact alarms are not requested, so reminders are inexact | Confirm inexact is acceptable |
| 31 | Duplicate window 5 minutes | Yes | |
| 32 | Procurement sections omitted | Yes | |

## Added during the build (not in Annex A)

- A category budget includes its subcategories.
- A weekly and a monthly budget for the same category may not overlap.
- A goal's transfer cannot be edited or deleted from the Transactions screen; change it on the goal.
- Fingerprint failures never count toward the PIN wait.
- A forgotten PIN cannot be recovered; clearing the app data is the only way back in.
- Notifications are inexact, and a reminder time already in the past is not scheduled.
