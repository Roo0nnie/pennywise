import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme.dart';
import '../widgets.dart';

/// Keys of the widgets the tour points at. Created once by the shell and
/// handed to the screens that own those widgets.
class TourKeys {
  final balance = GlobalKey(debugLabel: 'tour-balance');
  final wallets = GlobalKey(debugLabel: 'tour-wallets');
  final addButton = GlobalKey(debugLabel: 'tour-add');
  final nav = GlobalKey(debugLabel: 'tour-nav');
  final more = GlobalKey(debugLabel: 'tour-more');
}

/// One stop of the tour. A null [target] shows the card in the middle.
class TourStep {
  const TourStep({
    required this.target,
    required this.title,
    required this.body,
  });

  final GlobalKey? target;
  final String title;
  final String body;
}

/// The steps of the first-run tour, in order.
List<TourStep> tourSteps(AppLocalizations l10n, TourKeys keys) => [
  TourStep(
    target: null,
    title: l10n.pwTourWelcomeTitle,
    body: l10n.pwTourWelcomeBody,
  ),
  TourStep(
    target: keys.balance,
    title: l10n.pwTourBalanceTitle,
    body: l10n.pwTourBalanceBody,
  ),
  TourStep(
    target: keys.wallets,
    title: l10n.pwTourWalletsTitle,
    body: l10n.pwTourWalletsBody,
  ),
  TourStep(
    target: keys.addButton,
    title: l10n.pwTourAddTitle,
    body: l10n.pwTourAddBody,
  ),
  TourStep(
    target: keys.nav,
    title: l10n.pwTourNavTitle,
    body: l10n.pwTourNavBody,
  ),
  TourStep(
    target: keys.more,
    title: l10n.pwTourMoreTitle,
    body: l10n.pwTourMoreBody,
  ),
  TourStep(
    target: null,
    title: l10n.pwTourDoneTitle,
    body: l10n.pwTourDoneBody,
  ),
];

/// Dims the screen, cuts a hole around the current target and shows a card
/// with the explanation. It sits above the whole shell and takes every touch,
/// so nothing underneath can be tapped while the tour runs.
class GuidedTour extends StatefulWidget {
  const GuidedTour({
    super.key,
    required this.steps,
    required this.index,
    required this.onNext,
    required this.onBack,
    required this.onSkip,
  });

  final List<TourStep> steps;
  final int index;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final VoidCallback onSkip;

  @override
  State<GuidedTour> createState() => _GuidedTourState();
}

class _GuidedTourState extends State<GuidedTour> {
  List<TourStep> get steps => widget.steps;
  int get index => widget.index;

  @override
  void initState() {
    super.initState();
    // This widget has no size until it is laid out once, so measure again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// The target's box in this widget's own coordinates, or null.
  Rect? _targetRect(BuildContext context) {
    final box = steps[index].target?.currentContext?.findRenderObject();
    final here = context.findRenderObject();
    if (box is! RenderBox || here is! RenderBox) return null;
    if (!box.attached || !box.hasSize) return null;
    return here.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final step = steps[index];
    final last = index == steps.length - 1;
    final target = _targetRect(context);
    final pw = context.pw;
    final scheme = Theme.of(context).colorScheme;

    final buttons = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        if (!last)
          PwSurface(
            onTap: widget.onSkip,
            minHeight: 48,
            child: Text(l10n.pwTourSkip),
          ),
        if (index > 0)
          PwSurface(
            onTap: widget.onBack,
            minHeight: 48,
            child: Text(l10n.pwTourBack),
          ),
        PwSurface(
          onTap: widget.onNext,
          selected: true,
          minHeight: 48,
          child: Text(
            last ? l10n.pwTourFinish : l10n.pwTourNext,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );

    final card = Material(
      color: scheme.surface,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: pw.panelLine),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.pwTourStep(index + 1, steps.length),
                style: TextStyle(fontSize: 12, color: pw.muted),
              ),
              const SizedBox(height: 6),
              Semantics(
                header: true,
                child: Text(
                  step.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 8),
              Text(step.body, style: TextStyle(color: pw.dim, height: 1.4)),
              const SizedBox(height: 16),
              buttons,
            ],
          ),
        ),
      ),
    );

    return BlockSemantics(
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: step.title,
        child: Stack(
          children: [
            // Takes every touch so the screen underneath stays untouched.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: ExcludeSemantics(
                  child: CustomPaint(
                    painter: _ScrimPainter(
                      hole: target?.inflate(8),
                      ring: pw.accent,
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: CustomSingleChildLayout(
                delegate: _CardLayout(
                  target?.inflate(8),
                  MediaQuery.paddingOf(context) + const EdgeInsets.all(20),
                ),
                child: card,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter({required this.hole, required this.ring});

  final Rect? hole;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final path = hole == null
        ? screen
        : Path.combine(
            PathOperation.difference,
            screen,
            Path()..addRRect(
              RRect.fromRectAndRadius(hole!, const Radius.circular(22)),
            ),
          );
    canvas.drawPath(path, Paint()..color = const Color(0xCC020817));
    if (hole != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(hole!, const Radius.circular(22)),
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole || old.ring != ring;
}

/// Puts the card below the target when the target is in the upper half of the
/// screen, above it otherwise, and in the middle when there is no target.
class _CardLayout extends SingleChildLayoutDelegate {
  _CardLayout(this.target, this.margin);

  final Rect? target;
  final EdgeInsets margin;

  static const _gap = 14.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: constraints.maxWidth - margin.horizontal,
        maxHeight: (constraints.maxHeight - margin.vertical) * 0.85,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final t = target;
    final x = (size.width - childSize.width) / 2;
    if (t == null) {
      return Offset(
        x,
        margin.top + (size.height - margin.vertical - childSize.height) / 2,
      );
    }
    final below = t.center.dy < size.height / 2;
    final y = below ? t.bottom + _gap : t.top - _gap - childSize.height;
    final lowest = size.height - margin.bottom - childSize.height;
    return Offset(x, math.max(margin.top, math.min(y, lowest)));
  }

  @override
  bool shouldRelayout(_CardLayout old) =>
      old.target != target || old.margin != margin;
}
