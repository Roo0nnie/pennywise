import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/notification_prefs.dart';
import '../../application/profile_service.dart';
import '../../application/providers.dart';
import '../../application/settings_service.dart';
import '../../domain/formats.dart';
import '../../l10n/l10n.dart';
import '../../platform/system_settings.dart';
import '../data_settings.dart';
import '../lock/security_settings.dart';
import '../notification_settings.dart';
import '../theme.dart';
import '../toast.dart';
import '../widgets.dart';

/// Sections of the settings. Later tickets fill the empty ones.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final preferences =
        ref.watch(preferencesProvider).value ?? const Preferences();
    final settings = ref.read(settingsServiceProvider);
    final formats = preferences.formats;
    final sample = DateTime(2026, 12, 31);

    Widget section(String title, List<Widget> children) => PwPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (children.isEmpty)
            Text(l10n.pwNotBuiltYet, style: TextStyle(color: context.pw.muted))
          else
            ...children,
        ],
      ),
    );

    Widget choice<T>(
      String label,
      T value,
      List<(T, String)> options,
      Future<void> Function(T) save,
    ) => DropdownButtonFormField<T>(
      key: ValueKey((label, value)),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final (option, text) in options)
          DropdownMenuItem(value: option, child: Text(text)),
      ],
      onChanged: (v) {
        if (v != null) save(v);
      },
    );

    final weekdays = [
      l10n.pwMonday,
      l10n.pwTuesday,
      l10n.pwWednesday,
      l10n.pwThursday,
      l10n.pwFriday,
      l10n.pwSaturday,
      l10n.pwSunday,
    ];

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwSettings),
          const DatabaseSizeWarning(),
          section(l10n.pwProfile, [
            PwSurface(
              onTap: () => pwPush(context, const UsernameScreen()),
              child: Text(l10n.pwChangeUsername),
            ),
          ]),
          section(l10n.pwAppearance, [
            choice(l10n.pwTheme, preferences.theme, [
              (ThemeChoice.system, l10n.pwThemeSystem),
              (ThemeChoice.light, l10n.pwThemeLight),
              (ThemeChoice.dark, l10n.pwThemeDark),
            ], settings.setTheme),
            choice(l10n.pwDateFormat, formats.dateStyle, [
              for (final style in DateStyle.values)
                (style, AppFormats(dateStyle: style).date(sample)),
            ], settings.setDateStyle),
            choice(l10n.pwNumberFormat, formats.numberStyle, [
              for (final style in NumberStyle.values)
                (style, AppFormats(numberStyle: style).number(123456789)),
            ], settings.setNumberStyle),
            choice(
              l10n.pwFirstDayOfWeek,
              formats.firstDayOfWeek,
              [for (final (index, name) in weekdays.indexed) (index + 1, name)],
              settings.setFirstDayOfWeek,
            ),
            choice(
              l10n.pwBgtMonthStartDay,
              preferences.monthStartDay,
              [for (var day = 1; day <= 28; day++) (day, '$day')],
              settings.setMonthStartDay,
            ),
          ]),
          section(l10n.pwSecurity, const [SecuritySettings()]),
          section(l10n.pwNotifications, const [NotificationSettings()]),
          section(l10n.pwData, const [DeviceOnlyCard(), DataSettingsLinks()]),
          section(l10n.pwAbout, [
            Text(
              l10n.pwSchemaVersion(ref.watch(databaseProvider).schemaVersion),
            ),
            PwSurface(
              onTap: () {
                // Back to the main screen, then ask it to run the tour.
                Navigator.of(context).popUntil((route) => route.isFirst);
                ref.read(tourRequestProvider.notifier).request();
              },
              child: Text(l10n.pwTourReplay),
            ),
            PwSurface(
              onTap: () => pwPush(context, const DiagnosticsScreen()),
              child: Text(l10n.pwInsDiagnostics),
            ),
            PwSurface(
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref.read(systemSettingsProvider).openPrivacyPolicy();
                } on PlatformException {
                  // No browser: show the address so it can be typed elsewhere.
                  messenger.showSnackBar(
                    pwToast(
                      l10n.pwPrivacyPolicyFailed(privacyPolicyUrl),
                      tone: PwTone.error,
                    ),
                  );
                }
              },
              child: Text(l10n.pwPrivacyPolicy),
            ),
          ]),
        ],
      ),
    );
  }
}

class UsernameScreen extends ConsumerStatefulWidget {
  const UsernameScreen({super.key});

  @override
  ConsumerState<UsernameScreen> createState() => _UsernameState();
}

class _UsernameState extends ConsumerState<UsernameScreen> {
  late final String _original = ref.read(profileProvider).value?.username ?? '';
  late final _name = TextEditingController(text: _original);
  bool _invalid = false;
  bool _saved = false;

  bool get _dirty => !_saved && _name.text.trim() != _original;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!ProfileService.isValidUsername(_name.text)) {
      setState(() => _invalid = true);
      return;
    }
    if (_dirty) await ref.read(profileServiceProvider).rename(_name.text);
    if (!mounted) return;
    setState(() => _saved = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await pwConfirm(
              context,
              title: l10n.pwUnsavedTitle,
              body: l10n.pwUnsavedBody,
              action: l10n.pwDiscard,
            ) &&
            context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: PwScreen(
        child: PwList(
          children: [
            PwHeader(l10n.pwChangeUsername),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() => _invalid = false),
              decoration: InputDecoration(
                labelText: l10n.pwUsername,
                errorText: _invalid ? l10n.pwUsernameError : null,
              ),
            ),
            PwButton(label: l10n.pwSave, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
