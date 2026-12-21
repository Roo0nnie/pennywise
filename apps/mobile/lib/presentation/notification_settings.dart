import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/notification_prefs.dart';
import '../application/providers.dart';
import '../application/recurring_service.dart';
import '../application/settings_service.dart';
import '../l10n/l10n.dart';
import '../platform/notifications.dart';
import 'theme.dart';
import 'widgets.dart';

/// ST-4: what may notify, the default reminder, and the OS permission.
class NotificationSettings extends ConsumerStatefulWidget {
  const NotificationSettings({super.key});

  @override
  ConsumerState<NotificationSettings> createState() => _State();
}

class _State extends ConsumerState<NotificationSettings>
    with WidgetsBindingObserver {
  Future<bool> _enabled = Future.value(true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enabled = _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The user may come back from the system settings with it changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _enabled = _check());
    }
  }

  Future<bool> _check() async =>
      switch (ref.read(notificationServiceProvider)) {
        final NotificationStatus status => await status.isEnabled(),
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final prefs =
        ref.watch(preferencesProvider).value?.notifications ??
        const NotificationPrefs();
    final settings = ref.read(settingsServiceProvider);
    final controller = ref.read(notificationPrefsControllerProvider);

    Widget toggle(String label, bool value, Future<void> Function(bool) save) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          value: value,
          onChanged: save,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        FutureBuilder(
          future: _enabled,
          builder: (context, snapshot) => snapshot.data == false
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Text(
                      l10n.pwInsNotifDenied,
                      style: TextStyle(color: context.pw.over),
                    ),
                    PwSurface(
                      onTap: ref
                          .read(systemSettingsProvider)
                          .openNotificationSettings,
                      child: Text(l10n.pwInsOpenSettings),
                    ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
        toggle(
          l10n.pwInsNotifBudgets,
          prefs.budgets,
          settings.setNotifyBudgets,
        ),
        toggle(l10n.pwInsNotifBills, prefs.bills, controller.setBills),
        toggle(l10n.pwInsNotifGoals, prefs.goals, settings.setNotifyGoals),
        DropdownButtonFormField<int>(
          key: ValueKey(('lead', prefs.defaultLeadDays)),
          initialValue: prefs.defaultLeadDays ?? 0,
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.pwInsNotifLead),
          items: [
            DropdownMenuItem(value: 0, child: Text(l10n.pwRecNoReminder)),
            for (var days = 1; days <= maxReminderDays; days++)
              DropdownMenuItem(
                value: days,
                child: Text(l10n.pwRecReminderDays(days)),
              ),
          ],
          onChanged: (v) =>
              settings.setDefaultReminderDays(v == null || v == 0 ? null : v),
        ),
      ],
    );
  }
}
