import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'application/data_management.dart';
import 'application/providers.dart';
import 'application/settings_service.dart';
import 'data/database.dart';
import 'data/database_store.dart';
import 'domain/formats.dart';
import 'l10n/l10n.dart';
import 'presentation/formats_scope.dart';
import 'presentation/lock/lock_gate.dart';
import 'presentation/screens/onboarding_screen.dart';
import 'presentation/shell.dart';
import 'presentation/theme.dart';
import 'presentation/widgets.dart';

/// Opens the encrypted database, then shows onboarding or the app.
class PennyWiseApp extends StatefulWidget {
  const PennyWiseApp({
    super.key,
    required this.store,
    this.overrides = const [],
  });

  final DatabaseStore store;

  /// Replaces platform services in tests.
  final List<Override> overrides;

  @override
  State<PennyWiseApp> createState() => _PennyWiseAppState();
}

class _PennyWiseAppState extends State<PennyWiseApp> {
  late Future<AppDatabase> _database = widget.store.open();

  Future<void> _reset() async {
    await widget.store.erase();
    setState(() {
      _database = widget.store.open();
    });
  }

  /// Settings → Erase all data. The screens go first, so that nothing is
  /// reading while the connection closes; then the files and key are removed
  /// and a fresh database opens on onboarding.
  Future<void> _eraseAll(AppDatabase db) async {
    final next = Completer<AppDatabase>();
    setState(() {
      _database = next.future;
    });
    await WidgetsBinding.instance.endOfFrame;
    try {
      await db.close();
      await widget.store.erase();
      next.complete(widget.store.open());
    } catch (error) {
      next.completeError(error);
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _database,
    builder: (context, snapshot) {
      final ready = snapshot.connectionState == ConnectionState.done;
      final db = ready ? snapshot.data : null;
      if (db == null) {
        return _app(
          home: !ready
              ? const PwScreen(
                  child: Center(child: CircularProgressIndicator()),
                )
              : _UnreadableScreen(error: snapshot.error, onReset: _reset),
        );
      }
      // A new key drops every screen of the old database after a reset.
      return ProviderScope(
        key: ValueKey(db),
        overrides: [
          databaseProvider.overrideWithValue(db),
          databaseFileProvider.overrideWithValue(widget.store.file),
          eraseAllProvider.overrideWithValue(() => _eraseAll(db)),
          ...widget.overrides,
        ],
        child: Consumer(
          builder: (context, ref, _) => LockBackGuard(
            child: _app(
              key: ValueKey(db),
              preferences:
                  ref.watch(preferencesProvider).value ?? const Preferences(),
              home: const _Gate(),
              locked: true,
            ),
          ),
        ),
      );
    },
  );

  Widget _app({
    required Widget home,
    Preferences preferences = const Preferences(),
    Key? key,
    bool locked = false,
  }) => MaterialApp(
    key: key,
    onGenerateTitle: (context) => context.l10n.pwAppName,
    theme: pwTheme(Brightness.light),
    darkTheme: pwTheme(Brightness.dark),
    themeMode: switch (preferences.theme) {
      ThemeChoice.system => ThemeMode.system,
      ThemeChoice.light => ThemeMode.light,
      ThemeChoice.dark => ThemeMode.dark,
    },
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    // Above the navigator, so pushed screens see the formats too.
    builder: (context, child) {
      final app = FormatsScope(formats: preferences.formats, child: child!);
      // The lock needs the database, so it wraps only the opened app.
      return locked ? LockGate(child: app) : app;
    },
    home: home,
  );
}

class _Gate extends ConsumerWidget {
  const _Gate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final setupDone = ref.watch(setupDoneProvider);
    if (!profile.hasValue || !setupDone.hasValue) {
      return const PwScreen(child: SizedBox());
    }
    if (profile.value == null) return const WelcomeScreen();
    if (!setupDone.requireValue) return const SetupScreen();
    return const HomeShell();
  }
}

/// Reset is offered only for damaged data.
class _UnreadableScreen extends StatelessWidget {
  const _UnreadableScreen({required this.error, required this.onReset});

  final Object? error;
  final Future<void> Function() onReset;

  Future<void> _confirm(BuildContext context) async {
    final l10n = context.l10n;
    if (await pwConfirm(
      context,
      title: l10n.pwResetTitle,
      body: l10n.pwResetBody,
      action: l10n.pwReset,
    )) {
      await onReset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final damaged = error is DatabaseUnreadable;
    return PwScreen(
      child: PwList(
        children: [
          const SizedBox(height: 80),
          Text(
            damaged
                ? l10n.pwDamagedBody
                : error is MigrationFailed
                ? l10n.pwUpdateFailed
                : l10n.pwOpenFailed,
            textAlign: TextAlign.center,
          ),
          if (damaged)
            PwButton(label: l10n.pwReset, onPressed: () => _confirm(context)),
        ],
      ),
    );
  }
}
