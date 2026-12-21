import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/lock/app_lock_service.dart';
import '../../application/lock/lock_providers.dart';
import '../../l10n/l10n.dart';
import '../theme.dart';
import '../widgets.dart';

/// Title, hidden digits and a number pad. With [guarded] it shows the
/// failed-attempt countdown and blocks entry until it ends.
///
/// An on-screen pad, so no keyboard app ever sees the PIN.
class PinEntry extends ConsumerStatefulWidget {
  const PinEntry({
    super.key,
    required this.title,
    required this.onSubmit,
    this.guarded = false,
  });

  final String title;

  /// Returns the error to show, or null when the PIN was accepted.
  final Future<String?> Function(String pin) onSubmit;
  final bool guarded;

  @override
  ConsumerState<PinEntry> createState() => _PinEntryState();
}

class _PinEntryState extends ConsumerState<PinEntry> {
  String _pin = '';
  String? _error;
  bool _busy = false;
  Duration _cooldown = Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.guarded) _refreshCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshCooldown() async {
    final left = await ref.read(appLockServiceProvider).cooldownRemaining();
    if (!mounted) return;
    _timer?.cancel();
    setState(() => _cooldown = left);
    if (left == Duration.zero) return;
    // Count down on screen; the service decides when it is really over.
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_cooldown > const Duration(seconds: 1)) {
        setState(() => _cooldown -= const Duration(seconds: 1));
      } else {
        timer.cancel();
        _refreshCooldown();
      }
    });
  }

  void _digit(String digit) {
    if (_pin.length >= 6) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final pin = _pin;
    setState(() => _busy = true);
    String? error;
    try {
      error = await widget.onSubmit(pin);
    } finally {
      // A storage failure must not leave the pad dead.
      if (mounted) {
        setState(() {
          _busy = false;
          _pin = '';
          _error = error;
        });
      }
    }
    if (!mounted) return;
    if (widget.guarded) await _refreshCooldown();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final blocked = _cooldown > Duration.zero;
    final seconds = (_cooldown.inMilliseconds / 1000).ceil();
    final open = !blocked && !_busy;

    Widget key(Widget child, VoidCallback? onTap, [String? label]) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Opacity(
          opacity: onTap == null ? 0.4 : 1,
          child: PwSurface(
            label: label,
            onTap: onTap,
            minHeight: 56,
            padding: EdgeInsets.zero,
            child: child,
          ),
        ),
      ),
    );
    Widget digit(String d) => key(
      Text(d, style: const TextStyle(fontSize: 22)),
      open ? () => _digit(d) : null,
    );

    return Column(
      spacing: 12,
      children: [
        Text(
          widget.title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Semantics(
          label: l10n.pwLockDigitsEntered(_pin.length),
          child: ExcludeSemantics(
            child: Text(
              _pin.isEmpty ? '–' : '●' * _pin.length,
              style: const TextStyle(fontSize: 24, letterSpacing: 8),
            ),
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Text(
            blocked ? l10n.pwLockCooldown(seconds) : _error ?? '',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.pw.accent),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            children: [
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
              ])
                Row(children: [for (final d in row) digit(d)]),
              Row(
                children: [
                  key(
                    const Icon(Icons.backspace_outlined),
                    open && _pin.isNotEmpty
                        ? () => setState(
                            () => _pin = _pin.substring(0, _pin.length - 1),
                          )
                        : null,
                    l10n.pwLockDelete,
                  ),
                  digit('0'),
                  key(
                    const Icon(Icons.check_rounded),
                    open && AppLockService.isValidPin(_pin) ? _submit : null,
                    l10n.pwLockConfirm,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
