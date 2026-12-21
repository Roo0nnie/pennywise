import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/lock/lock_providers.dart';
import '../../l10n/l10n.dart';
import '../widgets.dart';
import 'lock_screen.dart';

/// Sits above the navigator, so every route, dialog and sheet is behind it.
/// Locks on idle and on return after the timeout, and keeps the window secure
/// while Privacy Mode is on.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate>
    with WidgetsBindingObserver {
  static const _tick = Duration(seconds: 1);

  Timer? _timer;
  Duration _idle = Duration.zero;
  String? _typed;

  /// Set while the app is in the background.
  Future<Duration>? _leftAt;
  bool _covered = false;
  bool? _secure;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    _timer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _active() => _idle = Duration.zero;

  bool _onKey(KeyEvent event) {
    _active();
    return false;
  }

  /// Text from the on-screen keyboard raises no pointer event, so a change in
  /// the focused field counts as activity too.
  void _onTick(Timer timer) {
    final text = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>()
        ?.textEditingValue
        .text;
    if (text != _typed) {
      _typed = text;
      _active();
      return;
    }
    _idle += _tick;
    final timeout = ref.read(lockSettingsProvider).value?.timeout;
    // Zero means "when the app is left", not "while it is in use".
    if (timeout != null && timeout > Duration.zero && _idle >= timeout) {
      ref.read(appLockProvider.notifier).lock();
    }
  }

  void _watchIdle(bool watch) {
    if (watch && _timer == null) {
      _active();
      _timer = Timer.periodic(_tick, _onTick);
    } else if (!watch) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_resume());
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      // `inactive` alone is a system dialog such as the biometric prompt.
      final lock = ref.read(appLockProvider);
      if (lock.enabled && !lock.locked && _leftAt == null) {
        _leftAt = ref.read(deviceWindowProvider).sinceBoot();
        setState(() => _covered = true);
        // Frames stop once the app is hidden. Draw the cover now, so the last
        // frame left on screen holds no data.
        WidgetsBinding.instance.scheduleForcedFrame();
      }
    }
  }

  Future<void> _resume() async {
    final leftAt = _leftAt;
    if (leftAt == null) return;
    final away =
        await ref.read(deviceWindowProvider).sinceBoot() - await leftAt;
    // Left again meanwhile: stay covered and keep the first leaving time.
    final now = WidgetsBinding.instance.lifecycleState;
    if (!mounted || (now != null && now != AppLifecycleState.resumed)) return;
    final timeout =
        ref.read(lockSettingsProvider).value?.timeout ?? Duration.zero;
    if (away >= timeout) ref.read(appLockProvider.notifier).lock();
    _leftAt = null;
    _active();
    setState(() => _covered = false);
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    final settings = ref.watch(lockSettingsProvider).value;
    if (settings != null && settings.privacy != _secure) {
      _secure = settings.privacy;
      unawaited(ref.read(deviceWindowProvider).setSecure(settings.privacy));
    }
    ref.listen(appLockProvider.select((s) => s.locked), (_, locked) {
      if (!locked) return;
      // The keyboard would keep typing into the hidden screen.
      FocusManager.instance.primaryFocus?.unfocus();
      ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    });

    final ready = lock.ready && settings != null;
    _watchIdle(ready && lock.enabled && !lock.locked && !_covered);
    final hidden = !ready || lock.locked || _covered;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _active(),
      onPointerMove: (_) => _active(),
      onPointerSignal: (_) => _active(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Kept while locked, so unsaved input survives an unlock.
          if (ready && lock.unlockedOnce)
            Offstage(
              key: const ValueKey('app'),
              offstage: hidden,
              child: TickerMode(
                enabled: !hidden,
                child: ExcludeFocus(excluding: hidden, child: widget.child),
              ),
            ),
          if (lock.failed)
            PwScreen(
              child: PwList(
                children: [
                  const SizedBox(height: 80),
                  Text(context.l10n.pwLockFailed, textAlign: TextAlign.center),
                  PwButton(
                    label: context.l10n.pwLockRetry,
                    onPressed: () => ref.read(appLockProvider.notifier).load(),
                  ),
                ],
              ),
            )
          else if (ready && lock.locked && !_covered)
            const LockScreen()
          else if (hidden)
            const PwScreen(child: SizedBox()),
        ],
      ),
    );
  }
}

/// Keeps the system back button away from the screens behind the lock. Goes
/// outside `MaterialApp`, so it is asked before the navigator.
class LockBackGuard extends ConsumerStatefulWidget {
  const LockBackGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LockBackGuard> createState() => _LockBackGuardState();
}

class _LockBackGuardState extends ConsumerState<LockBackGuard>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    final lock = ref.read(appLockProvider);
    if (lock.ready && !lock.locked) return false;
    await SystemNavigator.pop();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
