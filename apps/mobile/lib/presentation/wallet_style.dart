import 'package:flutter/material.dart';

import '../application/account_service.dart';
import '../domain/card_identity.dart';

/// Colours a wallet card can have. All carry white text at 4.5:1 or better.
const walletColors = <int>[
  0xFF1559D6, // blue
  0xFF0B7A4B, // green
  0xFFC62828, // red
  0xFFB45309, // amber
  0xFF7B1FA2, // purple
  0xFF00796B, // teal
  0xFFAD1457, // pink
  0xFF455A64, // slate
  0xFF303F9F, // indigo
  0xFF5D4037, // brown
];

/// Icons a wallet card can have, by the key stored in the database.
const walletIcons = <String, IconData>{
  'wallet': Icons.account_balance_wallet_rounded,
  'cash': Icons.payments_rounded,
  'bank': Icons.account_balance_rounded,
  'phone': Icons.smartphone_rounded,
  'card': Icons.credit_card_rounded,
  'savings': Icons.savings_rounded,
  'shop': Icons.shopping_bag_rounded,
  'travel': Icons.flight_rounded,
  'home': Icons.home_rounded,
  'star': Icons.star_rounded,
};

int defaultWalletColor(AccountType type) => switch (type) {
  AccountType.cash => 0xFF0B7A4B,
  AccountType.bank => 0xFF1559D6,
  AccountType.ewallet => 0xFF7B1FA2,
  AccountType.creditCard => 0xFF455A64,
  AccountType.savings => 0xFF00796B,
};

String defaultWalletIcon(AccountType type) => switch (type) {
  AccountType.cash => 'cash',
  AccountType.bank => 'bank',
  AccountType.ewallet => 'phone',
  AccountType.creditCard => 'card',
  AccountType.savings => 'savings',
};

Color walletColor(AccountBalance w) =>
    Color(w.color ?? defaultWalletColor(w.type));

IconData walletIcon(AccountBalance w) =>
    walletIcons[w.icon] ?? walletIcons[defaultWalletIcon(w.type)]!;

/// A ready-made name, type, colour and icon for a common wallet. It only
/// fills the form in: nothing is linked to the bank or service.
class WalletPreset {
  const WalletPreset(this.name, this.type, this.color, this.icon);

  final String name;
  final AccountType type;
  final int color;
  final String icon;
}

const walletPresets = <WalletPreset>[
  WalletPreset('Maya', AccountType.ewallet, 0xFF0B7A4B, 'phone'),
  WalletPreset('GCash', AccountType.ewallet, 0xFF1559D6, 'phone'),
  WalletPreset('BPI', AccountType.bank, 0xFFC62828, 'bank'),
  WalletPreset('BDO', AccountType.bank, 0xFF303F9F, 'bank'),
  WalletPreset('UnionBank', AccountType.bank, 0xFFB45309, 'bank'),
  WalletPreset('Metrobank', AccountType.bank, 0xFF455A64, 'bank'),
  WalletPreset('Landbank', AccountType.bank, 0xFF00796B, 'bank'),
];

/// The two colours of a card: the wallet colour and a darker shade of it.
(Color, Color) walletGradient(Color base) {
  final hsl = HSLColor.fromColor(base);
  final dark = hsl.withLightness((hsl.lightness * 0.72).clamp(0, 1)).toColor();
  return (base, dark);
}

/// The network mark a new wallet starts with: cards get one, cash and
/// e-wallets do not. The user can change it.
CardBrand defaultCardBrand(AccountType type) => switch (type) {
  AccountType.creditCard => CardBrand.visa,
  AccountType.bank => CardBrand.mastercard,
  _ => CardBrand.none,
};

/// The name printed on a card: the one the user typed, else their profile
/// name, else the wallet name.
String cardHolderName(AccountBalance wallet, String profileName) {
  final holder = wallet.cardHolder?.trim() ?? '';
  if (holder.isNotEmpty) return holder;
  return profileName.trim().isNotEmpty ? profileName.trim() : wallet.name;
}
