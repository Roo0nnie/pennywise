import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/account_service.dart';
import '../application/providers.dart';
import '../l10n/l10n.dart';
import 'formats_scope.dart';
import 'widgets.dart';

String accountTypeLabel(AppLocalizations l10n, AccountType type) =>
    switch (type) {
      AccountType.cash => l10n.pwTypeCash,
      AccountType.bank => l10n.pwTypeBank,
      AccountType.ewallet => l10n.pwTypeEwallet,
      AccountType.creditCard => l10n.pwTypeCreditCard,
      AccountType.savings => l10n.pwTypeSavings,
    };

/// Name, type and opening balance. Used by setup and the accounts screen.
class AccountForm extends ConsumerStatefulWidget {
  const AccountForm({super.key, this.account, this.onSaved});

  /// The account being edited, or null to create one.
  final AccountBalance? account;
  final VoidCallback? onSaved;

  @override
  ConsumerState<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<AccountForm> {
  late final _name = TextEditingController(text: widget.account?.name);
  final _balance = TextEditingController();
  late AccountType _type = widget.account?.type ?? AccountType.cash;
  String? _nameError;
  String? _balanceError;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_balance.text.isEmpty) {
      final opening = widget.account?.openingBalanceCentavos ?? 0;
      _balance.text = opening == 0 ? '0' : context.formats.number(opening);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    var text = _balance.text.trim();
    // Only a credit card may start below zero.
    final negative = text.startsWith('-') && _type == AccountType.creditCard;
    if (negative) text = text.substring(1);
    final amount = context.formats.parse(text);
    setState(() {
      _nameError = _name.text.trim().isEmpty ? l10n.pwRequired : null;
      _balanceError = amount == null ? l10n.pwAmountError : null;
    });
    if (_nameError != null || amount == null) return;
    setState(() => _busy = true);
    final service = ref.read(accountServiceProvider);
    final value = negative ? -amount : amount;
    if (widget.account case final account?) {
      await service.update(
        account.id,
        name: _name.text,
        type: _type,
        openingBalanceCentavos: value,
      );
    } else {
      await service.create(
        name: _name.text,
        type: _type,
        openingBalanceCentavos: value,
      );
    }
    if (mounted) widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: l10n.pwAccountName,
            errorText: _nameError,
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in AccountType.values)
              PwSurface(
                onTap: () => setState(() => _type = type),
                selected: type == _type,
                child: Text(accountTypeLabel(l10n, type)),
              ),
          ],
        ),
        TextField(
          controller: _balance,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: InputDecoration(
            labelText: l10n.pwOpeningBalance,
            prefixText: '₱ ',
            errorText: _balanceError,
          ),
        ),
        PwButton(label: l10n.pwSaveAccount, onPressed: _busy ? null : _save),
      ],
    );
  }
}
