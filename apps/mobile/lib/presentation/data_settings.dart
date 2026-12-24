import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/data_management.dart';
import '../application/providers.dart';
import '../l10n/l10n.dart';
import 'audit/audit_screens.dart';
import 'screens/reports_screen.dart';
import 'theme.dart';
import 'widgets.dart';
import 'toast.dart';

/// ST-8: always shown in Settings, and it cannot be dismissed. The text is
/// the same resource as the onboarding notice.
class DeviceOnlyCard extends StatelessWidget {
  const DeviceOnlyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 8,
          children: [
            Icon(Icons.phone_android_rounded, color: context.pw.accent),
            Expanded(
              child: Text(
                l10n.pwInsDeviceOnly,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        Text(l10n.pwDataLossNotice),
        PwSurface(
          onTap: () => pwPush(context, const ReportsScreen()),
          child: Text(l10n.pwInsExportReports),
        ),
      ],
    );
  }
}

/// ST-7: shown at the top of Settings once the database is 500 MB or more.
class DatabaseSizeWarning extends ConsumerWidget {
  const DatabaseSizeWarning({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(databaseBytesProvider).value ?? 0;
    if (bytes < databaseWarnBytes) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: PwPanel(
        child: Row(
          spacing: 12,
          children: [
            Icon(Icons.warning_amber_rounded, color: context.pw.over),
            Expanded(
              child: Text(context.l10n.pwInsSizeWarning(megabytes(bytes))),
            ),
          ],
        ),
      ),
    );
  }
}

/// ST-7: version, schema and size. Nothing financial, and not the username.
class DiagnosticsScreen extends ConsumerWidget {
  const DiagnosticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final schema = ref.watch(databaseProvider).schemaVersion;
    final bytes = ref.watch(databaseBytesProvider).value;
    final lines = [
      l10n.pwInsDiagLine(l10n.pwInsDiagVersion, appVersion),
      l10n.pwInsDiagLine(l10n.pwInsDiagSchema, '$schema'),
      if (bytes != null)
        l10n.pwInsDiagLine(
          l10n.pwInsDiagSize,
          l10n.pwInsSizeMb(megabytes(bytes)),
        ),
    ];
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwInsDiagnostics),
          PwPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [for (final line in lines) Text(line)],
            ),
          ),
          Text(l10n.pwInsDiagNote, style: TextStyle(color: context.pw.muted)),
          PwButton(
            label: l10n.pwInsCopyDiagnostics,
            icon: Icons.copy_rounded,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: lines.join('\n')));
              if (context.mounted) {
                pwMessage(context, l10n.pwInsCopied, tone: PwTone.success);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// ST-5 and ST-6 entries of the Data section.
class DataSettingsLinks extends StatelessWidget {
  const DataSettingsLinks({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        PwSurface(
          onTap: () => pwPush(context, const AuditScreen()),
          child: Text(l10n.pwInsAudit),
        ),
        PwSurface(
          onTap: () => pwPush(context, const EraseScreen()),
          child: Text(
            l10n.pwInsErase,
            style: TextStyle(color: context.pw.over),
          ),
        ),
      ],
    );
  }
}

/// ST-6: describes the loss, asks for the username, then asks again.
class EraseScreen extends ConsumerStatefulWidget {
  const EraseScreen({super.key});

  @override
  ConsumerState<EraseScreen> createState() => _EraseState();
}

class _EraseState extends ConsumerState<EraseScreen> {
  final _typed = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  String get _username => ref.read(profileProvider).value?.username ?? '';

  bool get _matches => _username.isNotEmpty && _typed.text.trim() == _username;

  Future<void> _erase() async {
    final l10n = context.l10n;
    if (!_matches) return;
    final sure = await pwConfirm(
      context,
      title: l10n.pwInsEraseConfirmTitle,
      body: l10n.pwInsEraseConfirmBody,
      action: l10n.pwInsEraseAction,
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    try {
      // Closes the database, removes the file and key, cancels jobs and
      // notifications, then shows onboarding. This screen goes with it.
      await ref.read(eraseAllProvider)();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      pwMessage(context, l10n.pwInsEraseFailed, tone: PwTone.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwInsErase),
          PwPanel(child: Text(l10n.pwInsEraseBody)),
          TextField(
            controller: _typed,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l10n.pwInsEraseType),
          ),
          PwButton(
            label: l10n.pwInsEraseButton,
            onPressed: _matches && !_busy ? _erase : null,
          ),
        ],
      ),
    );
  }
}
