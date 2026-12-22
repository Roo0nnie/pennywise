import 'package:flutter/material.dart';

import '../application/account_service.dart';
import '../l10n/l10n.dart';
import 'bank_card.dart';
import 'theme.dart';
import 'wallet_card.dart';
import 'wallet_style.dart';

/// The wallets of Home as full-size payment cards that swipe sideways. A tap
/// flips the card in view; the last page adds a wallet.
class WalletCarousel extends StatefulWidget {
  const WalletCarousel({
    super.key,
    required this.wallets,
    required this.profileName,
    required this.onOpen,
    required this.onAdd,
  });

  final List<AccountBalance> wallets;
  final String profileName;
  final ValueChanged<AccountBalance> onOpen;
  final VoidCallback onAdd;

  @override
  State<WalletCarousel> createState() => _WalletCarouselState();
}

class _WalletCarouselState extends State<WalletCarousel> {
  final _controller = PageController(viewportFraction: 0.9);
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pw = context.pw;
    final count = widget.wallets.length + 1;
    return LayoutBuilder(
      builder: (context, box) {
        // A card is 90% of the width, with a little air above and below.
        final height = box.maxWidth * 0.9 / cardAspect + 16;
        return Column(
          spacing: 8,
          children: [
            SizedBox(
              height: height,
              child: PageView.builder(
                controller: _controller,
                itemCount: count,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: index == widget.wallets.length
                      ? _AddPage(onTap: widget.onAdd)
                      : _CardPage(
                          wallet: widget.wallets[index],
                          profileName: widget.profileName,
                        ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                for (var i = 0; i < count; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == _page ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: i == _page ? pw.accent : pw.muted.withAlpha(120),
                    ),
                  ),
              ],
            ),
            if (_page < widget.wallets.length)
              TextButton(
                onPressed: () => widget.onOpen(widget.wallets[_page]),
                child: Text(l10n.pwWalletOpen),
              ),
          ],
        );
      },
    );
  }
}

class _CardPage extends StatelessWidget {
  const _CardPage({required this.wallet, required this.profileName});

  final AccountBalance wallet;
  final String profileName;

  @override
  Widget build(BuildContext context) => BankCard(
    name: wallet.name,
    holder: cardHolderName(wallet, profileName),
    identity: wallet.card,
    balanceCentavos: wallet.balanceCentavos,
    color: walletColor(wallet),
    brand: wallet.brand,
    icon: walletIcon(wallet),
    excluded: wallet.excludeFromTotal,
  );
}

class _AddPage extends StatelessWidget {
  const _AddPage({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: cardAspect,
    child: AddWalletCard(onTap: onTap, width: double.infinity),
  );
}
