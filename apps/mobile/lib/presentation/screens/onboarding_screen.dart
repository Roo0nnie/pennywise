import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/profile_service.dart';
import '../../application/providers.dart';
import '../../l10n/l10n.dart';
import '../account_form.dart';
import '../theme.dart';
import '../widgets.dart';

TextStyle _heroStyle(BuildContext context) => TextStyle(
  fontSize: 34,
  height: 1.15,
  fontWeight: FontWeight.w600,
  color: context.pw.hero,
);

/// Username and data-loss notice. Nothing is saved until acknowledged.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _name = TextEditingController();
  bool _noticeStep = false;
  bool _invalid = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() {
    final valid = ProfileService.isValidUsername(_name.text);
    setState(() {
      _invalid = !valid;
      _noticeStep = valid;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PwScreen(
      child: PwList(
        children: _noticeStep
            ? [
                const SizedBox(height: 32),
                Icon(
                  Icons.phonelink_lock_rounded,
                  size: 72,
                  color: context.pw.accent,
                ),
                Text(
                  l10n.pwNoticeTitle,
                  textAlign: TextAlign.center,
                  style: _heroStyle(context),
                ),
                PwPanel(child: Text(l10n.pwDataLossNotice)),
                PwButton(
                  label: l10n.pwUnderstand,
                  onPressed: () => ref
                      .read(profileServiceProvider)
                      .createProfile(_name.text),
                ),
              ]
            : [
                const SizedBox(height: 48),
                Text(
                  l10n.pwWelcomeTitle,
                  textAlign: TextAlign.center,
                  style: _heroStyle(context),
                ),
                Text(
                  l10n.pwWelcomeBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.pw.dim),
                ),
                const SizedBox(height: 48),
                TextField(
                  controller: _name,
                  inputFormatters: [LengthLimitingTextInputFormatter(30)],
                  textCapitalization: TextCapitalization.words,
                  onSubmitted: (_) => _next(),
                  decoration: InputDecoration(
                    labelText: l10n.pwUsername,
                    errorText: _invalid ? l10n.pwUsernameError : null,
                  ),
                ),
                PwButton(label: l10n.pwGetStarted, onPressed: _next),
              ],
      ),
    );
  }
}

/// First account, then optional starter categories. Resumes where it stopped:
/// the step is read from what is already saved.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  bool _starter = true;
  bool _busy = false;

  Future<void> _finish() async {
    setState(() => _busy = true);
    if (_starter) await ref.read(categoryServiceProvider).seedDefaults();
    await ref.read(profileServiceProvider).completeSetup();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accounts = ref.watch(accountsProvider).value;
    if (accounts == null) return const PwScreen(child: SizedBox());
    final heading = Theme.of(context).textTheme.headlineSmall;
    return PwScreen(
      child: PwList(
        children: accounts.isEmpty
            ? [Text(l10n.pwFirstAccount, style: heading), const AccountForm()]
            : [
                Text(l10n.pwCategoriesTitle, style: heading),
                PwPanel(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.pwStarterCategories),
                    value: _starter,
                    onChanged: (v) => setState(() => _starter = v),
                  ),
                ),
                PwButton(
                  label: l10n.pwFinish,
                  onPressed: _busy ? null : _finish,
                ),
              ],
      ),
    );
  }
}
