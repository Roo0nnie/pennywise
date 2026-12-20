# Terms of Reference: Penny Wise (PW)

Offline-First Personal Finance Mobile Application for Android. Items marked `[ASSUMED — verify]` are listed in Annex A.

## I. Project Title

Development of Penny Wise (PW), an Offline-First Personal Finance Mobile Application for Android, built with Flutter, for tracking income, expenses, budgets, savings, and financial activities, as a personal project.

## II. Background / Rationale

Individuals commonly track their money in notebooks, scattered spreadsheets, chat messages, or memory. Income and expense records are incomplete, budgets are set but never checked against actual spending, savings progress is unknown, and recurring bills are missed. Many existing finance apps require constant connectivity, force account creation, or store personal financial data on third-party servers. Users therefore cannot record a transaction at the moment it happens, especially in areas with weak or no signal, and they have little control over where their data resides.

This personal project proposes Penny Wise, an Android application built with Flutter that works fully offline and requires no login. A user simply enters a username and starts. All financial data is stored and processed locally on the device and never leaves it. Users can record transactions in seconds, set and monitor budgets, track savings goals, and receive local insights and reminders without any internet connection. The expected outcomes are better spending awareness, stronger budgeting discipline, privacy by design, and data-driven personal financial decisions. The app is intended for public release on Google Play (package name `com.ronnie.pennywise`) through the developer’s existing Google Play developer account. Android is the initial release target; iOS may be considered in a later phase, requiring a revision of this TOR.

## III. Objectives

### A. General Objective

To strengthen the individual user’s capability to record, monitor, and understand their personal finances reliably, privately, and without dependence on internet connectivity or online accounts.

### B. Specific Objectives

- Enable fast recording of income, expenses, and transfers, fully functional with no network connection and no login (Modules 5.1, 5.2, 5.3, 5.9).
- Help users plan and control spending through category budgets with threshold alerts (Modules 5.4, 5.5).
- Help users reach savings targets through goal tracking and progress visualization (Module 5.6).
- Prevent missed obligations and manual re-entry through recurring transactions and bill reminders (Module 5.7).
- Provide actionable financial insights through dashboards, trends, and summaries generated on-device (Module 5.8).
- Protect user data through local encryption, an optional app lock, and user-controlled export and deletion (Modules 5.1, 5.9, 5.10, 5.11).

## IV. Scope of Work

**Platform:** Android mobile application (Android 8.0 / API 26 and above), built with Flutter (Dart), package name `com.ronnie.pennywise`. Android is the only platform in the initial release. Mobile is the primary platform because the use case is on-the-go transaction capture. The application is strictly offline: it contains no online features of any kind. Because Flutter is cross-platform, the codebase shall be structured so that an iOS build can be added later without re-architecture `[ASSUMED — verify]`.

**Major work areas:**

- Requirements validation, UX/UI design, and clickable prototype.
- Application development, including the local database layer, business logic, and UI.
- Role-based access control and audit logging (always included).
- Report generation and data export (CSV/Excel/PDF/JSON).
- Quality assurance: unit, widget, integration, and acceptance testing on Android devices.
- Documentation, user guide, and Google Play release (minimal store listing, privacy policy, and Data Safety declaration) using the developer’s existing Google Play developer account.

**Out of scope:**

- Any online feature: cloud sync, cloud backup, online accounts, exchange-rate lookup, advertising, analytics, or crash-reporting services.
- Backup and restore of any kind (manual, automatic, or cloud), including phone-to-phone data transfer.
- Data import of any kind (including CSV).
- Login, passwords, or any authentication server (the username is a local display profile only).
- Multiple profiles on one device (one username per installation).
- Administrator console or back-office role.
- Viewer Mode / read-only sharing mode.
- Receipt photo attachments.
- Multi-currency support (Philippine Peso only).
- Languages other than English (strings shall be externalized so translations can be added later `[ASSUMED]`).
- Bank or e-wallet account linking and statement import.
- Real-money transactions, payments, or fund transfers.
- Investment trading, tax filing, and credit scoring.
- Branding and marketing work beyond a basic app icon and store listing.
- iOS, web, and desktop clients.

## V. Functional Requirements

### 5.1 Onboarding, Username Profile, and Optional App Lock

*Purpose: get a user started quickly with no login while optionally protecting locally stored data.*

- The system shall allow first-time users to start using the application by entering only a username, with no email address, password, or online account required.
- The system shall store the username locally for personalization (e.g., greeting, report headers) and shall allow the user to change it at any time in Settings `[ASSUMED 2–30 characters — verify]`.
- The system shall support exactly one username profile per installation.
- The system shall guide the user through initial setup: first account/wallet, starting balance, and optional starter categories. The currency is fixed to Philippine Peso (PHP, ₱).
- The system shall display, during onboarding, a one-time notice that all data is stored only on this device and will be permanently lost if the app is uninstalled, its data is cleared, or the device is lost, and that exported reports are the only way to keep a copy `[ASSUMED — verify]`.
- The system shall offer an optional 4–6 digit PIN and optional Android biometric unlock (fingerprint/face) as an app lock. The lock is disabled by default and can be enabled, changed, or disabled at any time in Settings.
- When app lock is enabled, the system shall lock the application after a configurable inactivity period (default 60 seconds `[ASSUMED]`) and shall enforce a cooldown after five consecutive failed PIN attempts `[ASSUMED]`.
- The system shall mask financial amounts in the Android recent-apps preview and block screenshots on sensitive screens (secure window flag) when the user enables “Privacy Mode” `[ASSUMED]`.

### 5.2 Account and Wallet Management

*Purpose: represent where the user’s money is held.*

- The system shall allow the user to create, edit, archive, and delete accounts of types Cash, Bank, E-Wallet, Credit Card, and Savings, each with name and opening balance in PHP.
- The system shall compute and display each account’s current balance from its opening balance and all associated transactions.
- The system shall allow transfers between accounts, recorded as a linked pair of entries that do not count as income or expense in reports.
- The system shall prevent deletion of an account with existing transactions unless the user chooses to archive it or reassign its transactions.
- The system shall allow the user to reconcile an account by entering the actual balance and shall create a labelled adjustment entry for any difference.

### 5.3 Transaction Management

*Purpose: the core workflow: record, review, correct, and close out financial activity.*

- The system shall allow the user to record an income, expense, or transfer in no more than three screen interactions from the home screen `[ASSUMED usability target — verify]`, capturing amount, date/time, account, category, optional payee, optional note, and optional tags.
- The system shall operate fully offline and shall persist every saved transaction locally before confirming success to the user.
- The system shall allow editing and deleting transactions, shall immediately update account balances, budgets, and insights, and shall record each change in the audit log.
- The system shall provide search and filtering by date range, amount range, category, account, tag, payee, and transaction type, returning results within 1 second for up to 50,000 records `[ASSUMED]`.
- The system shall warn the user of a possible duplicate when a transaction with the same amount, account, and category is entered within 5 minutes of another `[ASSUMED]`.
- The system shall support splitting a single transaction across multiple categories, with split amounts required to equal the total.

### 5.4 Category and Tag Management

*Purpose: organize transactions so budgets and insights are meaningful.*

- The system shall provide a default set of income and expense categories (e.g., Salary, Food, Transport, Utilities, Rent, Health, Education, Entertainment) `[ASSUMED]`.
- The system shall allow the user to create, rename, recolor, assign icons to, archive, and reorder custom categories and subcategories.
- The system shall require the user to reassign or archive existing transactions before a category in use can be deleted.
- The system shall allow free-form tags on transactions and shall list tags with usage counts for filtering.

### 5.5 Budget Management

*Purpose: plan spending and track it against actuals.*

- The system shall allow the user to create a budget per expense category or an overall budget for a period (weekly, monthly, or custom) with a specified limit amount in PHP.
- The system shall display budget progress as amount spent, amount remaining, and percentage consumed, updated immediately upon each transaction.
- The system shall generate local notifications when spending reaches a configurable warning threshold (default 80%) and when the limit is exceeded (100%) `[ASSUMED thresholds]`.
- The system shall allow unused budget amounts to roll over to the next period when the user enables “rollover” per budget `[ASSUMED]`.
- The system shall allow the user to copy the previous period’s budgets to the new period with one action.

### 5.6 Savings Goals

*Purpose: help the user save toward defined targets.*

- The system shall allow the user to create savings goals with name, target amount, optional target date, and optional linked savings account.
- The system shall allow contributions and withdrawals to a goal, recorded in the goal’s history and reflected in the balance of the linked account where applicable.
- The system shall display goal progress as percentage achieved, amount remaining, and, when a target date is set, the required monthly contribution to reach it.
- The system shall mark a goal as “Achieved” when its balance reaches the target and shall notify the user locally.

### 5.7 Recurring Transactions and Bill Reminders

*Purpose: reduce manual entry and prevent missed obligations.*

- The system shall allow the user to define recurring income or expense schedules (daily, weekly, monthly, yearly, or custom interval) with start date and optional end date.
- The system shall generate due recurring transactions automatically upon app launch or background execution (e.g., Android WorkManager), including those missed while the app was closed, each marked “auto-generated” `[ASSUMED]`.
- The system shall allow the user to set a reminder (e.g., 1–7 days before due) for bills and shall deliver it as a local notification, including the Android 13+ notification permission request and exact-alarm handling where required `[ASSUMED — verify]`.
- The system shall allow the user to skip, edit a single occurrence, or end a recurring schedule without altering past records.
- The system shall reschedule pending reminders after a device restart `[ASSUMED]`.

### 5.8 Financial Insights and Dashboard

*Purpose: turn recorded data into decisions, computed entirely on-device.*

- The system shall present a home dashboard showing the username greeting, total balance, current-period income, expenses, net cash flow, and budget status.
- The system shall display spending by category (pie/donut and ranked list) and income-vs-expense trends (bar/line) across selectable periods.
- The system shall compute and display the savings rate (net savings ÷ income) and compare it with the previous period `[ASSUMED metric]`.
- The system shall generate plain-language insights, such as “Food spending is 25% higher than last month” or “You are projected to exceed your Transport budget by ₱\[amount\],” using rule-based calculations on local data `[ASSUMED rule-based, not AI/ML — verify]`.
- The system shall display a month-end spending projection based on the average daily spend to date `[ASSUMED]`.
- The system shall render dashboards within 2 seconds for datasets of up to 50,000 transactions `[ASSUMED]`.

### 5.9 Offline-First Data Storage and Integrity

*Purpose: guarantee that the app works without connectivity and that stored data is never silently corrupted.*

- The system shall store all user data in an on-device encrypted relational database (e.g., SQLite) and shall require no network connection for any function.
- The system shall perform all database writes transactionally so that an interrupted write (crash, battery loss) does not corrupt or partially save a record.
- The system shall run an integrity check on launch and, if corruption is detected, shall inform the user plainly and offer to reset the app, since no backup exists to restore from `[ASSUMED — verify]`.
- The system shall version its database schema and shall migrate existing user data automatically and non-destructively on application updates.
- The system shall exclude app data from Android Auto Backup and device-to-device transfer (manifest backup disabled), so that no data leaves the device `[ASSUMED — verify]`.
- The system shall show, in Settings, a persistent reminder that data exists only on this device and shall provide a shortcut to export reports `[ASSUMED — verify]`.

### 5.10 Reports and Data Export

*Purpose: allow users to keep and analyze read-only copies of their records outside the app.*

- The system shall generate the reports listed in Section IX for any selected period, account, and category filter.
- The system shall export reports and raw data in PDF, Excel (.xlsx), CSV, and JSON formats, with the username shown in the report header.
- The system shall save or share exported files only through user-initiated actions via the Android Storage Access Framework or share sheet.
- The system shall state on the export screen that exported files are read-only copies and cannot be loaded back into the app `[ASSUMED — verify]`.

### 5.11 Settings, Audit Log, and Data Control

*Purpose: configuration, user control of data, and traceability.*

- The system shall provide settings for username, date/number format, first day of week, month start day (e.g., payday cycle), theme (light/dark), app lock, and notification preferences `[ASSUMED]`.
- The system shall maintain a local audit log recording creation, modification, and deletion of transactions, budgets, goals, accounts, and settings changes, with timestamp, action, entity, and previous/new values.
- The system shall allow the user to view and export the audit log but not to modify or delete individual entries.
- The system shall allow the user to permanently erase all application data with a double confirmation (typed username plus confirmation prompt), after which no data shall remain recoverable from the app `[ASSUMED confirmation method — verify]`.
- The system shall provide a local diagnostics screen (app version, schema version, database size) that contains no financial content `[ASSUMED]`.

## VI. User Roles and Access (RBAC) `[ASSUMED — verify]`

The application is single-device, single-profile, and has no login. Per project direction, there is no administrator role and no Viewer Mode, so there is one role.

| Role | Access Level / Permissions |
| --- | --- |
| Primary User (Username Owner) | Full access: create, edit, and delete accounts, transactions, categories, budgets, goals, and recurring items; export, optional app lock and security settings, username change, diagnostics, audit log viewing and export, and data erasure |

**Role ↔ Module mapping:** Primary User → 5.1–5.11 (all). Every module is used by this role.

## VII. Technical Specifications

- **Stack:** Flutter (Dart) targeting Android 8.0 (API 26) or higher (confirmed by owner), with the target SDK meeting current Google Play requirements. Application ID / package name: `com.ronnie.pennywise`. A clean/layered architecture with state management (e.g., BLoC or Riverpod) `[ASSUMED — verify]`. Platform-specific code shall be isolated behind interfaces to keep a future iOS port feasible `[ASSUMED]`.
- **Local storage:** SQLite-based relational database (e.g., Drift/sqflite) with an encrypted database layer (e.g., SQLCipher). Encryption keys are held in the Android Keystore (e.g., via flutter\_secure\_storage).
- **Identity:** the username is a local profile attribute stored on-device. No credentials, tokens, or identifiers are transmitted or stored off-device.
- **Hosting:** none. All processing is on-device. The application shall not require or use any server or cloud service.
- **Distribution:** signed Android App Bundle (AAB) for Google Play; signed APK for testing and direct installation `[ASSUMED — verify]`.
- **Security minimums:**
  - Role-based access per Section VI.
  - Encryption at rest with AES-256 for the database.
  - Encryption in transit with at least TLS 1.2 for any network call (none exist; retained as a standing requirement should a network feature ever be approved via a revised TOR).
  - Audit logs for all state changes (see 5.11).
  - No financial data or username in system logs.
  - No INTERNET permission declared.
- **Performance and scale** `[ASSUMED — verify]`:
  - Cold start in ≤3 seconds on a mid-range Android device (e.g., 4 GB RAM).
  - Support for ≥50,000 transactions.
  - Transaction save in ≤300 ms.
  - Database size warning at 500 MB.
- **Reliability:** No data loss on app crash or forced termination; transactional writes; automatic integrity check on launch.
- **Accessibility and localization:** Support for dynamic font scaling and TalkBack; English interface only, with all user-facing strings externalized to allow future translations `[ASSUMED — verify]`.
- **Data retention:** Financial records are retained on-device until the user deletes them or uninstalls the app. The audit log is retained for at least 1 year or until the user erases all data `[ASSUMED — verify]`.

## VIII. Integration & Interoperability

- **Named external systems:** none. The application is fully offline and has no integrations.
- **Data interchange:** export only, in CSV, Excel, PDF, and JSON, as defined in 5.10. No import.
- **Future integration:** none planned. Any online capability would require a revised TOR, the INTERNET permission, a secure documented integration (TLS 1.2+, RESTful APIs with JSON), a privacy review, and updated Google Play disclosures `[ASSUMED]`.
- **Android integration:** local notifications, WorkManager/AlarmManager, BiometricPrompt (optional app lock), Android Keystore, Storage Access Framework/file picker (export), and share sheet.
- **Deliverable:** data dictionary, database schema documentation, export file specifications and field mappings, and sample JSON export structures.

## IX. Reporting Requirements

Each report shall be filterable by period, account, and category, and exportable in PDF, Excel, CSV, and JSON on demand:

- **Transaction Register Report:** chronological list of all transactions with date, account, category, payee, amount, tags, and notes.
- **Income and Expense Statement:** total income, expenses by category, and net cash flow for a period.
- **Budget vs. Actual Report:** budgeted vs. spent amounts, variance, and percentage used per category, with exceeded budgets flagged.
- **Savings Goal Progress Report:** target, current balance, percentage achieved, contribution history, and projected completion date.
- **Account Balance Summary:** opening balance, inflows, outflows, adjustments, and closing balance per account.
- **Spending Trend and Category Analysis Report:** month-over-month comparisons and the top spending categories.
- **Recurring and Upcoming Bills Report:** scheduled items due in the next 30 days.
- **System Audit Trail Report:** complete log of activities and changes with timestamp, action, entity, and old/new values.

## X. Deliverables and Timeline

### A. Deliverables

- Implementation plan and project schedule.
- UX/UI designs and clickable prototype.
- Operational Penny Wise Android application (source code in a version-controlled repository, plus release builds: signed AAB and APK).
- Configured default categories, dashboards, notifications, and reports.
- Test documentation: test plan, test cases, and acceptance test report, including a device/Android-version test matrix `[ASSUMED]`.
- Technical documentation: architecture, database schema, data dictionary, and build/release guide.
- User guide.
- Google Play release package (published via the developer’s existing account): basic app icon, minimal store listing text, support email address, privacy policy, Data Safety declaration (no data collected), and content rating questionnaire `[ASSUMED minimal — verify]`.
- Turnover documents: source code, signing keystore and credentials (securely stored; losing the keystore prevents future updates), and support contact.

### B. Timeline `[ASSUMED durations — verify; no deadline given, sized for a solo personal project, adjust freely]`

| Activity | Target Timeline |
| --- | --- |
| Kickoff and Requirements | Within 5 working days from start |
| Design (UX/UI and prototype) | Within 10 working days after requirements approval |
| Development / Configuration | Within 40 working days after design approval |
| Testing (SIT/UAT) | Within 15 working days after development |
| Training and Go-Live (Google Play release) | Within 5 working days after testing |
| Final Acceptance and Turnover | Within 5 working days after go-live |

**Project duration:** approximately 80 working days (about 4 months) from start to final acceptance `[ASSUMED]`. Google Play review time may extend the go-live date `[ASSUMED — verify current Play policy]`.

## XI. Data Governance & Security

- All user data, including the username, is stored locally on the user’s device and is the exclusive property of the user. The developer acquires no ownership rights over it and has no access to it.
- The application shall comply with applicable data privacy law. In the Philippine context this is the Data Privacy Act of 2012 (RA 10173), including appropriate technical security measures and a clear in-app privacy notice `[ASSUMED jurisdiction — verify]`. As the app collects no data off-device, the privacy policy shall state that no personal or financial data is collected, transmitted, or shared with third parties.
- The application shall not transmit any personal or financial data off the device and shall include no third-party SDKs that collect data (no ads, analytics, or crash reporting).
- **Retention:** per Section VII; the user may export or erase all data at any time.
- **Data loss disclosure:** because no backup or restore exists, the app and its Google Play listing shall clearly state that data cannot be recovered after uninstallation, data clearing, or device loss `[ASSUMED — verify]`.
- **Portability:** full export in open/non-proprietary formats (CSV, JSON, XLSX) at no cost, with no vendor lock-in.
- **Deletion:** secure erasure of all application data upon user request. Data is removed on uninstallation, except export files the user saved to external storage.
- **Confidentiality:** real personal financial data shall not be used for testing; synthetic test data only.
- **Third-party components:** open-source libraries shall have compatible licenses and no known critical vulnerabilities at release (dependency scan required) `[ASSUMED]`.

## XII. Warranty and Support

- As a personal project, no contractual warranty applies. The developer intends to provide bug fixes and Android compatibility updates (including Google Play target-SDK changes) on a best-effort basis `[ASSUMED — verify]`.
- Severity-based targets (best effort) `[ASSUMED — verify]`:
  - Critical (data loss/corruption, app cannot launch): prioritized fix.
  - Major: addressed in the next release.
  - Minor: addressed as time allows.
- Support channel: a support email address listed on the Google Play listing.

## XIII. Procurement-Only Sections

Not applicable. This is a personal development project, not a procurement. Budget, payment milestones, supplier qualifications, and evaluation criteria are omitted.

## Annex A. Assumptions Register

| # | Item | Assumed value | Why assumed | Impact if wrong |
| --- | --- | --- | --- | --- |
| 1 | System acronym | “PW” for Penny Wise | Name given; acronym not given | Rename acronym; low impact |
| 2 | Future iOS | Code structured to allow a later iOS port; iOS out of scope | Flutter is cross-platform; owner said “currently” | If iOS is needed at launch, add build, testing, and App Store effort |
| 3 | Username rules | 2–30 characters | Not specified | Minor validation change |
| 4 | App lock | Optional, off by default; 60s auto-lock; lockout after 5 failed attempts; Privacy Mode | Owner said optional; thresholds are sane defaults | Minor configuration changes |
| 5 | Data erasure confirmation | Typed username plus confirmation prompt | No password exists to confirm with | Minor UX change |
| 6 | No backup or restore | No backup, restore, import, or phone-to-phone transfer; export only | Owner: “just offline, there is no backup”; “no need phone to phone” | Data is unrecoverable after uninstall, data clear, or device loss |
| 7 | Data-loss notices | Onboarding notice, Settings reminder, export-screen note, Play listing statement | Mitigates the no-backup risk | Users may lose data without understanding why |
| 8 | Corruption handling | Integrity check on launch; offer reset on corruption | No backup to restore from | Corrupted data cannot be repaired by the user |
| 9 | Auto Backup disabled | Android Auto Backup and device transfer disabled | Strictly offline requirement | If allowed, data would leave the device via Google backup |
| 10 | Encryption approach | SQLCipher/AES-256 with Android Keystore | Project security minimums | Affects library choice and performance |
| 11 | No INTERNET permission | App declares no network permission | Strictly offline, privacy by design | Any online feature needs the permission and a privacy review |
| 12 | Ads removed | No advertising, analytics, or third-party SDKs | Owner: “let remove the ads” | Reintroducing ads breaks the offline and no-data-collection promise |
| 13 | CSV import removed | No import feature | Owner: “remove the import csv” | None; export remains |
| 14 | Package name | com.ronnie.pennywise | Provided by owner | Cannot be changed after publishing on Google Play |
| 15 | Performance/scale | 50,000 transactions, ≤3s cold start, ≤2s dashboard | No volumes given | Query and index design may need revisiting |
| 16 | Insights are rule-based | No AI/ML | “Financial insights” unspecified | ML/AI would add scope |
| 17 | Budget alert thresholds | 80% warning, 100% exceeded | Common practice | Minor configuration changes |
| 18 | Retention | Audit log ≥1 year | No retention stated | Storage use and audit coverage change |
| 19 | Receipt attachments | Removed | Owner: “no need” | If wanted later, adds camera/storage handling |
| 20 | Language | English only; strings externalized | Owner: “currently English” | Translations later need minimal rework |
| 21 | Currency | PHP only | Owner: “currently just PESO” | Multi-currency later requires data model changes |
| 22 | Minimum Android version | Android 8.0 (API 26) | Owner: “android 8 above” | Lower or higher changes device coverage and testing |
| 23 | Distribution | Google Play (AAB) and signed APK; existing developer account | Owner confirmed public release and existing account | Private-only distribution removes Play deliverables |
| 24 | Minimal store identity | Basic icon, short listing text, and support email only | Owner: “no need” for extra identity work, but Google Play requires these items | Play submission is blocked without a listing and contact email |
| 25 | Timeline | \~80 working days | No deadline given; solo project | Resourcing and delivery date shift |
| 26 | Support/warranty | Best-effort, no contractual warranty | Personal project | Add formal SLA if commercialized |
| 27 | Jurisdiction/privacy law | Data Privacy Act of 2012 (RA 10173) | Philippine context | Different legal requirements if released elsewhere |
| 28 | Architecture and state management | Layered/clean architecture with BLoC or Riverpod | Not stated | Minor; implementation-team choice |
| 29 | Recurring transaction generation | App launch plus WorkManager background run; reminders rescheduled after reboot | Offline constraint | May need Android background-execution and battery-optimization review |
| 30 | Android 13+ notification and exact-alarm permissions | Requested at runtime where required | Needed for local reminders on modern Android | Reminders may fail silently on some devices if not handled |
| 31 | Duplicate-detection window | 5 minutes | Reasonable default | Minor tuning |
| 32 | Non-procurement context | Section XIII omitted | Personal project | Add sections if it becomes a procurement |

## Annex B. Open Questions

None. All previously open questions have been resolved by the owner. Remaining `[ASSUMED — verify]` items are listed in Annex A for a final verification sweep before ticket generation.
