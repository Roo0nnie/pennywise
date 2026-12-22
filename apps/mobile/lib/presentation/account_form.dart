import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/account_service.dart';
import '../application/providers.dart';
import '../domain/card_identity.dart';
import '../l10n/l10n.dart';
import 'amount_input.dart';
import 'bank_card.dart';
import 'formats_scope.dart';
import 'theme.dart';
import 'wallet_style.dart';
import 'widgets.dart';

String accountTypeLabel(AppLocalizations l10n, AccountType type) =>
    switch (type) {
      AccountType.cash => l10n.pwTypeCash,
      AccountType.bank => l10n.pwTypeBank,
      AccountType.ewallet => l10n.pwTypeEwallet,
      AccountType.creditCard => l10n.pwTypeCreditCard,
      AccountType.savings => l10n.pwTypeSavings,
    };

/// A wallet's name, type, starting balance, look and whether it counts in the
/// total. Used by setup and the wallets screens.
class AccountForm extends ConsumerStatefulWidget {
  const AccountForm({super.key, this.account, this.onSaved});

  /// The wallet being edited, or null to create one.
  final AccountBalance? account;
  final VoidCallback? onSaved;

  @override
  ConsumerState<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<AccountForm> {
  late final _name = TextEditingController(text: widget.account?.name);
  final _balance = TextEditingController();
  late AccountType _type = widget.account?.type ?? AccountType.cash;
  late int? _color = widget.account?.color;
  late String? _icon = widget.account?.icon;
  late bool _exclude = widget.account?.excludeFromTotal ?? false;
  late final _holder = TextEditingController(text: widget.account?.cardHolder);

  /// The network mark; null until chosen, then it follows the wallet type.
  late CardBrand? _brand = widget.account == null
      ? null
      : widget.account!.brand;

  /// The made-up details: the wallet's own, or fresh ones that the preview
  /// shows and that are saved with a new wallet.
  late final CardIdentity _identity =
      widget.account?.card ?? CardIdentity.random(Random.secure());
  String? _nameError;
  String? _balanceError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // The preview card follows the name as it is typed.
    _name.addListener(() => setState(() {}));
    _balance.addListener(() => setState(() {}));
    _holder.addListener(() => setState(() {}));
  }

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
    _holder.dispose();
    super.dispose();
  }

  void _usePreset(WalletPreset preset) => setState(() {
    _name.text = preset.name;
    _type = preset.type;
    _color = preset.color;
    _icon = preset.icon;
  });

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
        color: _color,
        icon: _icon,
        excludeFromTotal: _exclude,
        cardHolder: _holder.text,
        cardBrand: _brand ?? defaultCardBrand(_type),
      );
    } else {
      await service.create(
        name: _name.text,
        type: _type,
        openingBalanceCentavos: value,
        color: _color,
        icon: _icon,
        excludeFromTotal: _exclude,
        cardHolder: _holder.text,
        cardBrand: _brand ?? defaultCardBrand(_type),
        card: _identity,
      );
    }
    if (mounted) widget.onSaved?.call();
  }

  /// A row of round choices, each at least 48 by 48.
  Widget _choices<T>({
    required List<T> values,
    required T? selected,
    required Widget Function(T value) swatch,
    required String Function(int index) label,
    required void Function(T value) onPick,
  }) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (final (i, value) in values.indexed)
        Semantics(
          button: true,
          selected: value == selected,
          label: label(i + 1),
          excludeSemantics: true,
          onTap: () => onPick(value),
          child: InkResponse(
            onTap: () => onPick(value),
            radius: 28,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: value == selected
                          ? context.pw.ink
                          : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: swatch(value),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final profileName = ref.watch(profileProvider).value?.username ?? '';
    final color = Color(_color ?? defaultWalletColor(_type));
    final icon = walletIcons[_icon] ?? walletIcons[defaultWalletIcon(_type)]!;
    // The preview follows the typed balance; a minus counts for credit cards.
    final typed = _balance.text.trim();
    final parsed = context.formats.parse(typed.replaceFirst('-', ''));
    final balance = parsed == null
        ? 0
        : (typed.startsWith('-') && _type == AccountType.creditCard
              ? -parsed
              : parsed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: BankCard(
              name: _name.text.trim().isEmpty ? l10n.pwAccountName : _name.text,
              holder: _holder.text.trim().isNotEmpty
                  ? _holder.text.trim()
                  : (profileName.isNotEmpty ? profileName : _name.text),
              identity: _identity,
              balanceCentavos: balance,
              color: color,
              brand: _brand ?? defaultCardBrand(_type),
              icon: icon,
              excluded: _exclude,
            ),
          ),
        ),
        Center(
          child: Text(
            l10n.pwCardFlipHint,
            style: TextStyle(fontSize: 12, color: context.pw.muted),
          ),
        ),
        if (widget.account == null) ...[
          Text(l10n.pwWalletPresets, style: TextStyle(color: context.pw.muted)),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in walletPresets)
                PwSurface(
                  onTap: () => _usePreset(preset),
                  child: Text(preset.name),
                ),
            ],
          ),
        ],
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: l10n.pwAccountName,
            errorText: _nameError,
          ),
        ),
        TextField(
          controller: _holder,
          textCapitalization: TextCapitalization.words,
          maxLength: 26,
          decoration: InputDecoration(
            labelText: l10n.pwCardHolderField,
            helperText: l10n.pwCardHolderHint,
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
          inputFormatters: amountFormatters(context, allowNegative: true),
          decoration: InputDecoration(
            labelText: l10n.pwOpeningBalance,
            prefixText: '₱ ',
            errorText: _balanceError,
          ),
        ),
        Text(l10n.pwCardNetwork, style: TextStyle(color: context.pw.muted)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final brand in CardBrand.values)
              PwSurface(
                onTap: () => setState(() => _brand = brand),
                selected: brand == (_brand ?? defaultCardBrand(_type)),
                child: Text(switch (brand) {
                  CardBrand.visa => 'Visa',
                  CardBrand.mastercard => 'Mastercard',
                  CardBrand.none => l10n.pwCardNetworkNone,
                }),
              ),
          ],
        ),
        Text(l10n.pwWalletColor, style: TextStyle(color: context.pw.muted)),
        _choices<int>(
          values: walletColors,
          selected: _color,
          swatch: (c) => CircleAvatar(radius: 16, backgroundColor: Color(c)),
          label: l10n.pwWalletColorOption,
          onPick: (c) => setState(() => _color = c),
        ),
        Text(l10n.pwWalletIcon, style: TextStyle(color: context.pw.muted)),
        _choices<String>(
          values: walletIcons.keys.toList(),
          selected: _icon,
          swatch: (key) => CircleAvatar(
            radius: 16,
            backgroundColor: color,
            child: Icon(walletIcons[key], size: 18, color: Colors.white),
          ),
          label: l10n.pwWalletIconOption,
          onPick: (key) => setState(() => _icon = key),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.pwWalletExclude),
          subtitle: Text(l10n.pwWalletExcludeHint),
          value: _exclude,
          onChanged: (value) => setState(() => _exclude = value),
        ),
        PwButton(label: l10n.pwSaveAccount, onPressed: _busy ? null : _save),
      ],
    );
  }
}
