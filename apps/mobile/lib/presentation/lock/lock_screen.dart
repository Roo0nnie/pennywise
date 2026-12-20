import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/lock/lock_providers.dart';
import '../../l10n/l10n.dart';
import '../widgets.dart';
import 'pin_entry.dart';

/// Shown over the whole app while it is locked. Shows no user data.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _prompted = false;
  bool _prompting = false;

  Future<void> _biometrics() async {
    if (_prompting) return;
    _prompting = true;
    await ref
        .read(appLockProvider.notifier)
        .unlockWithBiometrics(context.l10n.pwLockBiometricReason);
    _prompting = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final offered =
        (ref.watch(lockSettingsProvider).value?.biometric ?? false) &&
        (ref.watch(biometricsAvailableProvider).value ?? false);
    // Ask once when the screen appears; after that only on request.
    if (offered && !_prompted) {
      _prompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_biometrics());
      });
    }
    return PwScreen(
      child: PwList(
        children: [
          const SizedBox(height: 24),
          const Icon(Icons.lock_rounded, size: 40),
          PinEntry(
            title: l10n.pwLockEnterPin,
            guarded: true,
            onSubmit: (pin) async {
              final check = await ref
                  .read(appLockProvider.notifier)
                  .unlock(pin);
              return check.ok ? null : l10n.pwLockWrongPin;
            },
          ),
          if (offered)
            TextButton.icon(
              onPressed: _biometrics,
              icon: const Icon(Icons.fingerprint_rounded),
              label: Text(l10n.pwLockUseBiometrics),
            ),
        ],
      ),
    );
  }
}
