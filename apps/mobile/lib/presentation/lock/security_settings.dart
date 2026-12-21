import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/lock/lock_providers.dart';
import '../../application/providers.dart';
import '../../application/settings_service.dart';
import '../../l10n/l10n.dart';
import '../widgets.dart';
import 'pin_screen.dart';

/// The Security section of Settings.
class SecuritySettings extends ConsumerWidget {
  const SecuritySettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final enabled = ref.watch(appLockProvider).enabled;
    final lock = ref.watch(lockSettingsProvider).value ?? const LockSettings();
    final biometrics = ref.watch(biometricsAvailableProvider).value;
    final settings = ref.read(settingsServiceProvider);

    Widget toggle(
      String title,
      String subtitle,
      bool value,
      ValueChanged<bool>? onChanged,
    ) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: onChanged,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        toggle(
          l10n.pwLockTitle,
          l10n.pwLockSubtitle,
          enabled,
          (on) =>
              pwPush(context, PinScreen(on ? PinTask.enable : PinTask.disable)),
        ),
        if (enabled) ...[
          PwSurface(
            onTap: () => pwPush(context, const PinScreen(PinTask.change)),
            child: Text(l10n.pwLockChangePin),
          ),
          DropdownButtonFormField<int>(
            key: ValueKey(lock.timeout),
            initialValue: lock.timeout.inSeconds,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.pwLockAfter),
            items: [
              for (final seconds in LockSettings.timeouts)
                DropdownMenuItem(
                  value: seconds,
                  child: Text(switch (seconds) {
                    0 => l10n.pwLockImmediately,
                    < 120 => l10n.pwLockSeconds(seconds),
                    _ => l10n.pwLockMinutes(seconds ~/ 60),
                  }),
                ),
            ],
            onChanged: (value) {
              if (value != null) settings.setLockTimeout(value);
            },
          ),
          toggle(
            l10n.pwLockBiometric,
            biometrics == false
                ? l10n.pwLockNoBiometrics
                : l10n.pwLockBiometricSubtitle,
            lock.biometric && biometrics == true,
            biometrics == true ? settings.setBiometricUnlock : null,
          ),
        ],
        toggle(
          l10n.pwLockPrivacy,
          l10n.pwLockPrivacySubtitle,
          lock.privacy,
          settings.setPrivacyMode,
        ),
      ],
    );
  }
}
