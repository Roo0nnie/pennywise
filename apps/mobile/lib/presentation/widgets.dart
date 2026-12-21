import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'formats_scope.dart';
import 'theme.dart';

const categoryIcons = <String, IconData>{
  'food': Icons.restaurant_rounded,
  'transport': Icons.directions_bus_rounded,
  'utilities': Icons.bolt_rounded,
  'rent': Icons.home_work_rounded,
  'health': Icons.favorite_rounded,
  'education': Icons.school_rounded,
  'entertainment': Icons.movie_rounded,
  'salary': Icons.work_rounded,
  'freelance': Icons.laptop_rounded,
  'gifts': Icons.card_giftcard_rounded,
  'other-income': Icons.savings_rounded,
};

/// Screen background and safe area shared by every screen.
class PwScreen extends StatelessWidget {
  const PwScreen({super.key, required this.child, this.bottomBar});

  final Widget child;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(gradient: context.pw.gradient),
    child: Scaffold(
      extendBody: true,
      bottomNavigationBar: bottomBar,
      body: SafeArea(bottom: false, child: child),
    ),
  );
}

/// Scrolling page body with the standard margins.
class PwList extends StatelessWidget {
  const PwList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.fromLTRB(
      20,
      16,
      20,
      24 + MediaQuery.paddingOf(context).bottom,
    ),
    children: [
      for (final child in children) ...[child, const SizedBox(height: 16)],
    ],
  );
}

class PwPanel extends StatelessWidget {
  const PwPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.pw.panel,
    // Cards lift off the pale light background. In dark mode the panel is
    // see-through, so a shadow would show through it.
    elevation: Theme.of(context).brightness == Brightness.light ? 3 : 0,
    shadowColor: const Color(0x330A3794),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: BorderSide(color: context.pw.panelLine),
    ),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      child: child,
    ),
  );
}

/// Tappable surface: glass by default, blue gradient when [selected].
class PwSurface extends StatelessWidget {
  const PwSurface({
    super.key,
    required this.onTap,
    required this.child,
    this.selected = false,
    this.radius = 22,
    this.minHeight = 48,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.label,
  });

  final VoidCallback? onTap;
  final Widget child;
  final bool selected;
  final double radius;
  final double minHeight;
  final EdgeInsets padding;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label,
      // An explicit label replaces the glyph inside (a bare "." key).
      excludeSemantics: label != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: shape,
          child: Ink(
            decoration: BoxDecoration(
              gradient: selected ? pwActiveGradient : null,
              color: selected ? null : context.pw.glass,
              borderRadius: shape,
              border: Border.all(color: context.pw.glassLine),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight, minWidth: 48),
              child: Padding(
                padding: padding,
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  // White on the blue gradient in both themes.
                  child: selected
                      ? IconTheme.merge(
                          data: const IconThemeData(color: Colors.white),
                          child: DefaultTextStyle.merge(
                            style: const TextStyle(color: Colors.white),
                            child: child,
                          ),
                        )
                      : child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The main action: tall gradient button with a blue glow.
class PwButton extends StatelessWidget {
  const PwButton({super.key, required this.label, this.onPressed, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onPressed == null ? 0.5 : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x610A6EFF),
            blurRadius: 28,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: PwSurface(
        onTap: onPressed,
        selected: true,
        radius: 20,
        minHeight: 60,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon), const SizedBox(width: 8)],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Large amount with faded centavos. Shrinks instead of clipping.
class PwAmount extends StatelessWidget {
  const PwAmount(this.centavos, {super.key, this.size = 46});

  final int centavos;
  final double size;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text.rich(
      TextSpan(
        text: '${centavos < 0 ? '−' : ''}₱${context.formats.whole(centavos)}',
        children: [
          TextSpan(
            text: context.formats.fraction(centavos),
            style: TextStyle(color: context.pw.faded),
          ),
        ],
      ),
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w600),
    ),
  );
}

/// Icon, two lines of text and a trailing amount.
class PwRow extends StatelessWidget {
  const PwRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.amount,
    this.amountColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String amount;
  final Color? amountColor;

  @override
  Widget build(BuildContext context) {
    // From 1.5x the amount drops under the text instead of squeezing it.
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final amountText = Text(
      amount,
      style: TextStyle(fontWeight: FontWeight.w600, color: amountColor),
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: context.pw.glass,
              child: Icon(icon, size: 20, color: context.pw.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: context.pw.muted),
                  ),
                  if (stacked) amountText,
                ],
              ),
            ),
            if (!stacked) ...[const SizedBox(width: 8), amountText],
          ],
        ),
      ),
    );
  }
}

/// Back button and centred title of a pushed screen.
class PwHeader extends StatelessWidget {
  const PwHeader(this.title, {super.key, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Tooltip(
        message: MaterialLocalizations.of(context).backButtonTooltip,
        excludeFromSemantics: true,
        child: PwSurface(
          label: MaterialLocalizations.of(context).backButtonTooltip,
          onTap: () => Navigator.of(context).maybePop(),
          padding: EdgeInsets.zero,
          radius: 24,
          child: const Icon(Icons.chevron_left_rounded),
        ),
      ),
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ),
      action ?? const SizedBox(width: 48),
    ],
  );
}

Future<void> pwPush(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

/// Yes/no question. False when dismissed.
Future<bool> pwConfirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

void pwMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
