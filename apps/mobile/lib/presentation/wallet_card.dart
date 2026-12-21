import 'package:flutter/material.dart';

import '../application/account_service.dart';
import '../l10n/l10n.dart';
import 'formats_scope.dart';
import 'wallet_style.dart';
import 'widgets.dart';

/// A wallet as a card: colour, icon, name and balance.
class WalletCard extends StatelessWidget {
  const WalletCard({
    super.key,
    required this.name,
    required this.typeLabel,
    required this.balanceCentavos,
    required this.color,
    required this.icon,
    this.excluded = false,
    this.onTap,
    this.width = 176,
  });

  /// A card for a saved wallet.
  factory WalletCard.of(
    BuildContext context,
    AccountBalance wallet, {
    VoidCallback? onTap,
    double width = 176,
    String Function(AccountType)? typeLabel,
  }) => WalletCard(
    name: wallet.name,
    typeLabel: typeLabel?.call(wallet.type) ?? '',
    balanceCentavos: wallet.balanceCentavos,
    color: walletColor(wallet),
    icon: walletIcon(wallet),
    excluded: wallet.excludeFromTotal,
    onTap: onTap,
    width: width,
  );

  final String name;
  final String typeLabel;
  final int balanceCentavos;
  final Color color;
  final IconData icon;
  final bool excluded;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (top, bottom) = walletGradient(color);
    final balance = context.formats.money(balanceCentavos);
    return Semantics(
      button: onTap != null,
      label: '$name, $balance${excluded ? ', ${l10n.pwWalletNotInTotal}' : ''}',
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Ink(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [top, bottom],
                ),
                boxShadow: [
                  BoxShadow(
                    color: bottom.withAlpha(90),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: Colors.white, size: 24),
                      const Spacer(),
                      if (excluded)
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              l10n.pwWalletNotInTotal,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  if (typeLabel.isNotEmpty)
                    Text(
                      typeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      balance,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The tile at the end of the wallet row that adds a wallet.
class AddWalletCard extends StatelessWidget {
  const AddWalletCard({super.key, required this.onTap, this.width = 150});

  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: PwSurface(
      onTap: onTap,
      radius: 22,
      minHeight: 120,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.add_circle_outline_rounded, size: 28),
          const SizedBox(height: 8),
          Text(
            context.l10n.pwWalletAdd,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}
