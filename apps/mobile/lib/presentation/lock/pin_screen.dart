import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/lock/lock_providers.dart';
import '../../l10n/l10n.dart';
import '../widgets.dart';
import 'pin_entry.dart';
import '../toast.dart';

enum PinTask { enable, change, disable }

enum _Step { current, choose, repeat }

/// Set up, change or turn off the PIN. The last two ask for the current PIN.
class PinScreen extends ConsumerStatefulWidget {
  const PinScreen(this.task, {super.key});

  final PinTask task;

  @override
  ConsumerState<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends ConsumerState<PinScreen> {
  late _Step _step = widget.task == PinTask.enable
      ? _Step.choose
      : _Step.current;
  String _chosen = '';

  Future<String?> _submit(String pin) async {
    final l10n = context.l10n;
    final controller = ref.read(appLockProvider.notifier);
    switch (_step) {
      case _Step.current:
        final check = await ref.read(appLockServiceProvider).verify(pin);
        if (!check.ok) return l10n.pwLockWrongPin;
        if (widget.task == PinTask.disable) {
          await controller.disable();
          _close(l10n.pwLockTurnedOff);
        } else if (mounted) {
          setState(() => _step = _Step.choose);
        }
      case _Step.choose:
        setState(() {
          _chosen = pin;
          _step = _Step.repeat;
        });
      case _Step.repeat:
        if (pin != _chosen) {
          setState(() => _step = _Step.choose);
          return l10n.pwLockMismatch;
        }
        await controller.setPin(pin);
        _close(l10n.pwLockSaved);
    }
    return null;
  }

  void _close(String message) {
    if (!mounted) return;
    pwMessage(context, message, tone: PwTone.success);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(switch (widget.task) {
            PinTask.enable => l10n.pwLockSetUp,
            PinTask.change => l10n.pwLockChangePin,
            PinTask.disable => l10n.pwLockTurnOff,
          }),
          PinEntry(
            // The guarded step has its own state; later steps share one, so a
            // mismatch keeps its error.
            key: ValueKey(_step == _Step.current),
            title: switch (_step) {
              _Step.current => l10n.pwLockCurrentPin,
              _Step.choose => l10n.pwLockNewPin,
              _Step.repeat => l10n.pwLockRepeatPin,
            },
            guarded: _step == _Step.current,
            onSubmit: _submit,
          ),
        ],
      ),
    );
  }
}
