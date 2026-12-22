import 'package:flutter/material.dart';

import '../application/account_service.dart';
import '../domain/card_identity.dart';
import '../l10n/l10n.dart';
import 'bank_card.dart';
import 'formats_scope.dart';
import 'wallet_style.dart';
import 'widgets.dart';

/// A wallet as a small payment card: name, network mark, last four digits
/// and balance. See [BankCard] for the large one that flips.
class WalletCard extends StatelessWidget {
  const WalletCard({
    super.key,
    required this.name,
    required this.typeLabel,
    required this.balanceCentavos,
    required this.color,
    required this.icon,
    this.last4 = '',
    this.brand = CardBrand.none,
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
    last4: wallet.card.last4,
    brand: wallet.brand,
    excluded: wallet.excludeFromTotal,
    onTap: onTap,
    width: width,
  );

  final String name;
  final String typeLabel;
  final int balanceCentavos;
  final Color color;
  final IconData icon;
  final String last4;
  final CardBrand brand;
  final bool excluded;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final balance = context.formats.money(balanceCentavos);
    const ink = Colors.white;
    // From 1.4x the last digits drop out rather than squeeze the balance.
    final showLast4 =
        last4.isNotEmpty && MediaQuery.textScalerOf(context).scale(1) < 1.4;
    return Semantics(
      button: onTap != null,
      label: '$name, $balance${excluded ? ', ${l10n.pwWalletNotInTotal}' : ''}',
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
        width: width,
        // A card's proportions at normal text size; taller when the text is
        // larger, so nothing is cut.
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: width / cardAspect),
          child: IntrinsicHeight(
            child: CardSurface(
              color: color,
              radius: 18,
              // A plain transparent material: it only gives the tap its ripple.
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            BrandMark(
                              brand: brand,
                              scale: 0.62,
                              fallback: icon,
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            if (typeLabel.isNotEmpty)
                              Flexible(
                                child: Text(
                                  typeLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (excluded) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white24,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    l10n.pwWalletNotInTotal,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const Spacer(),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  balance,
                                  style: const TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 19,
                                  ),
                                ),
                              ),
                            ),
                            if (showLast4) ...[
                              const SizedBox(width: 6),
                              Text(
                                '•• $last4',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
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
      radius: 18,
      // The height of a wallet card at normal text size; taller when larger.
      minHeight: 176 / cardAspect,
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
