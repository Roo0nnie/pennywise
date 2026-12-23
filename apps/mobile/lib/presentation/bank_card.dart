import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/card_identity.dart';
import '../l10n/l10n.dart';
import 'formats_scope.dart';
import 'wallet_style.dart';

/// Width over height of a real payment card (ISO/IEC 7810 ID-1).
const cardAspect = 1.586;

/// The text on a card is always white: the wallet colours are all dark enough
/// for it, and the sheen on top only lightens a corner.
const _ink = Colors.white;

/// A wallet as a payment card that flips between its front and back on tap.
///
/// The number, expiry and code are made up (see [CardIdentity]). The card
/// fills the width it is given; everything inside scales with it.
class BankCard extends StatefulWidget {
  const BankCard({
    super.key,
    required this.name,
    required this.holder,
    required this.identity,
    required this.balanceCentavos,
    required this.color,
    this.brand = CardBrand.none,
    this.icon = Icons.account_balance_wallet_rounded,
    this.excluded = false,
    this.flipped = false,
  });

  /// The wallet name, printed at the top.
  final String name;

  /// The name on the card.
  final String holder;
  final CardIdentity identity;
  final int balanceCentavos;
  final Color color;
  final CardBrand brand;

  /// Drawn in place of a network mark when the card has none.
  final IconData icon;
  final bool excluded;

  /// Which side shows first.
  final bool flipped;

  @override
  State<BankCard> createState() => BankCardState();
}

class BankCardState extends State<BankCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
    value: widget.flipped ? 1 : 0,
  );

  bool get isFlipped => _turn.value > 0.5;

  @override
  void didUpdateWidget(BankCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flipped != widget.flipped) _animateTo(widget.flipped);
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _animateTo(bool back) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.value = back ? 1 : 0;
    } else {
      _turn.animateTo(back ? 1 : 0, curve: Curves.easeInOutCubic);
    }
  }

  /// Turns the card over.
  void flip() => _animateTo(!isFlipped);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final formats = context.formats;
    final card = widget.identity;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 340.0;
        final scale = width / 340;
        return AnimatedBuilder(
          animation: _turn,
          builder: (context, _) {
            final back = _turn.value > 0.5;
            final label = back
                ? l10n.pwCardBack(
                    widget.name,
                    card.grouped,
                    card.expiry,
                    card.cvv,
                  )
                : l10n.pwCardFront(
                    widget.name,
                    card.last4,
                    formats.hideAmounts
                        ? l10n.pwAmountHidden
                        : formats.money(widget.balanceCentavos),
                  );
            return Semantics(
              button: true,
              label: label,
              excludeSemantics: true,
              onTap: flip,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: flip,
                child: SizedBox(
                  width: width,
                  height: width / cardAspect,
                  // Text on a card does not grow with the system font size:
                  // the card keeps its proportions, as a real one does.
                  child: MediaQuery.withNoTextScaling(
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0012)
                        ..rotateY(_turn.value * math.pi),
                      // Past halfway the back faces us; it is drawn mirrored,
                      // so turn it the other way to read it.
                      child: back
                          ? Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.rotationY(math.pi),
                              child: _Back(
                                scale: scale,
                                color: widget.color,
                                holder: widget.holder,
                                identity: card,
                              ),
                            )
                          : _Front(
                              scale: scale,
                              name: widget.name,
                              holder: widget.holder,
                              identity: card,
                              balance: formats.money(widget.balanceCentavos),
                              color: widget.color,
                              brand: widget.brand,
                              icon: widget.icon,
                              excluded: widget.excluded,
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// The card's body: the wallet colour as a deep gradient with a glass sheen,
/// a hairline edge and faint arcs, like a pressed card.
class CardSurface extends StatelessWidget {
  const CardSurface({
    super.key,
    required this.color,
    required this.radius,
    required this.child,
    this.dark = false,
  });

  final Color color;
  final double radius;
  final Widget child;

  /// A darker body, for the back.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final (top, bottom) = walletGradient(color);
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [bottom, Color.lerp(bottom, Colors.black, 0.55)!]
              : [top, bottom],
        ),
        border: Border.all(color: Colors.white.withAlpha(60)),
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: CustomPaint(
          painter: _SheenPainter(dark: dark),
          child: child,
        ),
      ),
    );
  }
}

class _SheenPainter extends CustomPainter {
  const _SheenPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // Light from the top left, as on glass.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.9, -1.1),
          radius: 1.1,
          colors: [Colors.white.withAlpha(dark ? 36 : 82), Colors.transparent],
        ).createShader(rect),
    );
    // A soft diagonal band across the card.
    final band = Path()
      ..moveTo(size.width * 0.52, 0)
      ..lineTo(size.width * 0.82, 0)
      ..lineTo(size.width * 0.34, size.height)
      ..lineTo(size.width * 0.04, size.height)
      ..close();
    canvas.drawPath(band, Paint()..color = Colors.white.withAlpha(14));
    // Arcs at the right edge.
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.004
      ..color = Colors.white.withAlpha(dark ? 12 : 22);
    final center = Offset(size.width * 1.02, size.height * 0.5);
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(center, size.height * (0.28 + i * 0.13), arc);
    }
  }

  @override
  bool shouldRepaint(_SheenPainter old) => old.dark != dark;
}

class _Front extends StatelessWidget {
  const _Front({
    required this.scale,
    required this.name,
    required this.holder,
    required this.identity,
    required this.balance,
    required this.color,
    required this.brand,
    required this.icon,
    required this.excluded,
  });

  final double scale;
  final String name, holder, balance;
  final CardIdentity identity;
  final Color color;
  final CardBrand brand;
  final IconData icon;
  final bool excluded;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = scale;
    TextStyle style(double size, {FontWeight? weight, double? spacing}) =>
        TextStyle(
          color: _ink,
          fontSize: size * s,
          fontWeight: weight,
          letterSpacing: spacing == null ? null : spacing * s,
          height: 1.15,
        );
    return CardSurface(
      color: color,
      radius: 22 * s,
      child: Padding(
        padding: EdgeInsets.fromLTRB(22 * s, 20 * s, 22 * s, 18 * s),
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
                    style: style(17, weight: FontWeight.w700),
                  ),
                ),
                SizedBox(width: 8 * s),
                BrandMark(brand: brand, scale: s, fallback: icon),
              ],
            ),
            SizedBox(height: 14 * s),
            Row(
              children: [
                ChipMark(scale: s),
                SizedBox(width: 10 * s),
                // The contactless symbol, turned the way it is printed.
                RotatedBox(
                  quarterTurns: 1,
                  child: Icon(
                    Icons.wifi_rounded,
                    color: _ink.withAlpha(200),
                    size: 24 * s,
                  ),
                ),
                if (excluded) ...[
                  const Spacer(),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: _ink.withAlpha(46),
                      borderRadius: BorderRadius.circular(20 * s),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8 * s,
                        vertical: 3 * s,
                      ),
                      child: Text(
                        l10n.pwWalletNotInTotal,
                        style: style(10.5, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const Spacer(),
            Text(
              l10n.pwCardYourBalance,
              style: style(11).copyWith(color: _ink.withAlpha(190)),
            ),
            SizedBox(height: 2 * s),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                balance,
                style: style(30, weight: FontWeight.w800, spacing: -0.5),
              ),
            ),
            SizedBox(height: 10 * s),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    holder.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style(12.5, weight: FontWeight.w600, spacing: 1.2),
                  ),
                ),
                SizedBox(width: 8 * s),
                Text(
                  identity.expiry,
                  style: style(12.5, weight: FontWeight.w600, spacing: 1),
                ),
                SizedBox(width: 12 * s),
                Text(
                  '•••• ${identity.last4}',
                  style: style(13.5, weight: FontWeight.w700, spacing: 1.4),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Back extends StatelessWidget {
  const _Back({
    required this.scale,
    required this.color,
    required this.holder,
    required this.identity,
  });

  final double scale;
  final Color color;
  final String holder;
  final CardIdentity identity;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = scale;
    TextStyle style(double size, {FontWeight? weight, double? spacing}) =>
        TextStyle(
          color: _ink,
          fontSize: size * s,
          fontWeight: weight,
          letterSpacing: spacing == null ? null : spacing * s,
          height: 1.15,
        );
    return CardSurface(
      color: color,
      radius: 22 * s,
      dark: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: 26 * s),
          // The magnetic stripe.
          Container(height: 46 * s, color: Colors.black.withAlpha(235)),
          SizedBox(height: 16 * s),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 22 * s),
            child: Row(
              children: [
                // The signature strip, with the name written on it.
                Expanded(
                  child: Container(
                    height: 38 * s,
                    padding: EdgeInsets.symmetric(horizontal: 10 * s),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1EFE8),
                      borderRadius: BorderRadius.circular(4 * s),
                    ),
                    child: Text(
                      holder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: const Color(0xFF30303A),
                        fontSize: 15 * s,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 8 * s),
                Container(
                  width: 56 * s,
                  height: 38 * s,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4 * s),
                  ),
                  child: Text(
                    identity.cvv,
                    style: TextStyle(
                      color: const Color(0xFF111114),
                      fontSize: 16 * s,
                      fontWeight: FontWeight.w700,
                      fontStyle: FontStyle.italic,
                      letterSpacing: 1.5 * s,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(right: 22 * s, top: 3 * s),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                l10n.pwCardCvv,
                style: style(
                  9.5,
                  spacing: 1,
                ).copyWith(color: _ink.withAlpha(170)),
              ),
            ),
          ),
          const Spacer(),
          Padding(
            padding: EdgeInsets.fromLTRB(22 * s, 0, 22 * s, 16 * s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    identity.grouped,
                    style: style(21, weight: FontWeight.w600, spacing: 2.4),
                  ),
                ),
                SizedBox(height: 6 * s),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      l10n.pwCardValidThru,
                      style: style(
                        8.5,
                        spacing: 0.8,
                      ).copyWith(color: _ink.withAlpha(170)),
                    ),
                    SizedBox(width: 6 * s),
                    Text(
                      identity.expiry,
                      style: style(13, weight: FontWeight.w600, spacing: 1),
                    ),
                    SizedBox(width: 16 * s),
                    Expanded(
                      child: Text(
                        l10n.pwCardDisclaimer,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style(8.5).copyWith(color: _ink.withAlpha(150)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The EMV chip: a gold plate with its contact lines.
class ChipMark extends StatelessWidget {
  const ChipMark({super.key, required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(42 * scale, 31 * scale),
    painter: const _ChipPainter(),
  );
}

class _ChipPainter extends CustomPainter {
  const _ChipPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final plate = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height * 0.2),
    );
    canvas.drawRRect(
      plate,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF3E3B0), Color(0xFFC9A850), Color(0xFFE6CF86)],
        ).createShader(rect),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.height * 0.045
      ..color = const Color(0xFF6B5420).withAlpha(150);
    final w = size.width, h = size.height;
    canvas
      ..drawLine(Offset(w * 0.34, 0), Offset(w * 0.34, h), line)
      ..drawLine(Offset(w * 0.66, 0), Offset(w * 0.66, h), line)
      ..drawLine(Offset(0, h * 0.5), Offset(w, h * 0.5), line)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.34, h * 0.3, w * 0.32, h * 0.4),
          Radius.circular(h * 0.1),
        ),
        line,
      );
    canvas.drawRRect(plate, line..strokeWidth = size.height * 0.05);
  }

  @override
  bool shouldRepaint(_ChipPainter old) => false;
}

/// The network mark at the top right: a wordmark, two circles, or the wallet
/// icon when the card has no network.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    required this.brand,
    required this.scale,
    required this.fallback,
  });

  final CardBrand brand;
  final double scale;
  final IconData fallback;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return ExcludeSemantics(
      child: switch (brand) {
        CardBrand.visa => Text(
          'VISA',
          style: TextStyle(
            color: _ink,
            fontSize: 20 * s,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            letterSpacing: 0.5 * s,
          ),
        ),
        CardBrand.mastercard => SizedBox(
          width: 40 * s,
          height: 25 * s,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                child: _circle(25 * s, const Color(0xFFEB001B)),
              ),
              Positioned(
                right: 0,
                child: _circle(25 * s, const Color(0xFFF79E1B).withAlpha(235)),
              ),
            ],
          ),
        ),
        CardBrand.none => Icon(fallback, color: _ink, size: 24 * s),
      },
    );
  }

  Widget _circle(double size, Color color) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: SizedBox.square(dimension: size),
  );
}
