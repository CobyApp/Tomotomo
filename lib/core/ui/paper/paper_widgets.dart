import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_tokens.dart';
import 'paper_loading.dart';
import 'paper_tokens.dart';

/// Small coral group heading used above card groups and list sections. One
/// shared style so every screen's section labels match.
class PaperSectionLabel extends StatelessWidget {
  const PaperSectionLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: context.paper.inkSoft,
        ),
      ),
    );
  }
}

/// Selectable pill chip in the paper style (coral when selected). One shared
/// control for every chip row — speaking level, friend language, notebook
/// segment — so they all look and behave identically.
class PaperChip extends StatelessWidget {
  const PaperChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    // The pill measures 42pt tall, 2pt under the 44pt minimum, and chips are the
    // only way to pick a level / language / notebook segment. The InkWell — the
    // part that receives the tap — is stretched to 44 while the pill keeps its
    // size, so the sticker look is unchanged. The pill is opaque, so it already
    // hid the ink splash; that does not change either.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(PaperRadii.pill),
        onTap: onTap,
        child: SizedBox(
          height: kMinTapTarget,
          child: Center(
            widthFactor: 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9.5),
              decoration: BoxDecoration(
                // Accent fill when selected; a hairline outline otherwise.
                color: selected ? p.coralDeep : p.card,
                borderRadius: BorderRadius.circular(PaperRadii.pill),
                border: Border.all(
                  color: selected ? p.coralDeep : p.cardEdge,
                  width: 1.5,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? paperOnAccent(context) : p.ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// White card lifted by a soft shadow. When [onTap] is set it dims slightly
/// while pressed, with a light haptic tick.
class PaperCard extends StatefulWidget {
  const PaperCard({super.key, required this.child, this.padding, this.onTap});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  State<PaperCard> createState() => _PaperCardState();
}

class _PaperCardState extends State<PaperCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final tappable = widget.onTap != null;
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      padding: widget.padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // A pressed card dims a touch instead of sliding.
        color: _down ? Color.alphaBlend(p.ink.withValues(alpha: 0.04), p.card) : p.card,
        borderRadius: BorderRadius.circular(PaperRadii.card),
        boxShadow: paperCardShadow(context),
      ),
      child: widget.child,
    );
    if (!tappable) return card;
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap!();
      },
      child: card,
    );
  }
}

/// Solid accent call-to-action.
class PaperButton extends StatefulWidget {
  const PaperButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    this.busy = false,
    this.costPoints,
    this.secondary = false,
  });
  final String label;

  /// A quieter, tinted button for an optional action next to the main one.
  final bool secondary;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  /// When set, shows a small "{n}P" cost pill after the label — used on
  /// point-spending actions so the cost sits next to the action itself.
  final int? costPoints;

  /// When true, shows a small white [PaperLoading] instead of the label and
  /// ignores taps — same size/shape, no layout jump.
  final bool busy;

  @override
  State<PaperButton> createState() => _PaperButtonState();
}

class _PaperButtonState extends State<PaperButton> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final enabled = widget.onPressed != null && !widget.busy;
    // coralDeep (not coral) keeps the white label at/near WCAG AA contrast in
    // both light and dark — same reasoning as PaperTheme.filledButtonTheme.
    // The shadow is a further-darkened derivative so the pressable "paper
    // bottom edge" stays visible against the coralDeep fill.
    final fill = widget.secondary ? p.stampBlue : p.coralDeep;
    final label = !enabled
        ? p.inkSoft
        : widget.secondary
        ? p.coralDeep
        : paperOnAccent(context);
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTap: widget.busy
          ? null
          : widget.onPressed == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              widget.onPressed!();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        width: widget.expand ? double.infinity : null,
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(
          // Solid accent; darkens slightly while pressed.
          color: enabled
              ? (_down ? Color.lerp(fill, p.ink, 0.12) : fill)
              : p.cardEdge,
          borderRadius: BorderRadius.circular(PaperRadii.button),
        ),
        child: widget.busy
            ? SizedBox(
                height: 20,
                child: Center(
                  child: PaperLoading(size: 8, color: label),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 18, color: label),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: label,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  if (widget.costPoints != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: label.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${widget.costPoints}P',
                        style: TextStyle(
                          color: label,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Compact accent icon-button for app-bar actions (add friend, etc.): a solid
/// circle inside a 44pt tap area, with a light haptic.
class PaperRoundButton extends StatefulWidget {
  const PaperRoundButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = 38,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final String? tooltip;

  @override
  State<PaperRoundButton> createState() => _PaperRoundButtonState();
}

class _PaperRoundButtonState extends State<PaperRoundButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final btn = GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onPressed?.call();
      },
      child: SizedBox(
        width: kMinTapTarget,
        height: kMinTapTarget,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 90),
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _down ? Color.lerp(p.coralDeep, p.ink, 0.12) : p.coralDeep,
            ),
            child: Icon(
              widget.icon,
              color: paperOnAccent(context),
              size: widget.size * 0.5,
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip == null) return btn;
    return Tooltip(message: widget.tooltip!, child: btn);
  }
}

/// Dashed-border stamp/ticket (points balance, dates, badges).
class StampTicket extends StatelessWidget {
  const StampTicket({super.key, required this.child, this.rotate = 0});
  final Widget child;
  final double rotate;
  @override
  Widget build(BuildContext context) {
    // Soft tinted tag; [rotate] is kept for API compatibility and ignored.
    final p = context.paper;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: p.stampBlue,
        borderRadius: BorderRadius.circular(8),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: p.ink,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        child: child,
      ),
    );
  }
}

/// Round avatar frame for a photo, initial or placeholder glyph.
class PolaroidAvatar extends StatelessWidget {
  const PolaroidAvatar({
    super.key,
    required this.child,
    this.size = 52,
    this.rotate = -0.04,
  });
  final Widget child;
  final double size;
  final double rotate; // retained for API compatibility; no longer rotated.
  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: p.stampBlue, shape: BoxShape.circle),
      child: ClipOval(child: Center(child: child)),
    );
  }
}

/// One-shot springy entrance (fade + rise) for list items — the reference's
/// card "pop-in". Runs once when the item is first built; later items finish a
/// touch later so a list cascades in. Keep [index] to the on-screen position.
class PaperEntrance extends StatelessWidget {
  const PaperEntrance({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 300 + (index.clamp(0, 8) * 55)),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 18),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// A glossy top sheen for filled "jelly/sticker" elements (buttons, the
/// selected nav pill, chips, the send button). Apply as a `foregroundDecoration`
/// so a soft white highlight sits over the top half of the fill and fades out by
/// the middle — the light-catching look that reads as a 3D sticker, not a flat
/// rectangle. Pass the element's own [borderRadius] (or `shape: circle`).
BoxDecoration stickerGloss({
  BorderRadius? borderRadius,
  BoxShape shape = BoxShape.rectangle,
  double strength = 0.28,
}) {
  // Retired with the sticker look: fills are flat now. Kept so callers that
  // still pass it as a foregroundDecoration compile and draw nothing.
  return const BoxDecoration();
}

/// Sticker-style progress bar: a paper track with a thick ink border and a
/// hotpink→purple gradient fill. Pass `value` in 0..1 for determinate; pass
/// null for an indeterminate sliding sweep. One shared bar so every progress
/// surface (model download, onboarding) looks identical.
class PaperProgressBar extends StatefulWidget {
  const PaperProgressBar({super.key, required this.value, this.height = 8});
  final double? value;
  final double height;

  @override
  State<PaperProgressBar> createState() => _PaperProgressBarState();
}

class _PaperProgressBarState extends State<PaperProgressBar>
    with SingleTickerProviderStateMixin {
  // Assigned in initState (not a lazy `late final = …`) so it always exists
  // while the widget is active — a lazy field would first initialize inside
  // dispose() for a determinate bar that never touches it, crashing on a
  // deactivated widget.
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
    if (widget.value == null) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant PaperProgressBar old) {
    super.didUpdateWidget(old);
    // Only spin for the indeterminate state.
    if (widget.value == null && !_c.isAnimating) {
      _c.repeat();
    } else if (widget.value != null && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final radius = BorderRadius.circular(999);
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: p.cardEdge,
        borderRadius: radius,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final fill = DecoratedBox(
              decoration: BoxDecoration(
                color: p.coralDeep,
                borderRadius: radius,
              ),
            );
            if (widget.value != null) {
              // heightFactor: 1 is essential — without it the fill gets loose
              // height constraints and collapses to 0px, so the bar looks empty
              // even while the percentage climbs.
              return FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: widget.value!.clamp(0.0, 1.0),
                heightFactor: 1.0,
                child: fill,
              );
            }
            // Indeterminate: a block sweeps left→right.
            final blockW = w * 0.4;
            return AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final dx = (w + blockW) * _c.value - blockW;
                return Stack(
                  children: [
                    Positioned(
                      left: dx,
                      top: 0,
                      bottom: 0,
                      width: blockW,
                      child: fill,
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Plain "no photo yet" placeholder: a single clean person glyph on a soft
/// neutral fill. Deliberately simple (not a cartoon face) — used as the default
/// profile image for any friend without a picked photo. Drop it in as the child
/// of a [PolaroidAvatar] or any clipped circle.
class PersonAvatarGlyph extends StatelessWidget {
  const PersonAvatarGlyph({super.key, this.size = 52});
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Container(
      color: p.stampBlue,
      alignment: Alignment.center,
      child: Icon(
        Icons.person_rounded,
        size: size * 0.56,
        color: p.coralDeep.withValues(alpha: 0.7),
      ),
    );
  }
}

/// Decorative washi-tape strip; place with Positioned on featured cards.
class WashiTape extends StatelessWidget {
  const WashiTape({
    super.key,
    this.width = 46,
    this.height = 15,
    this.rotate = -0.07,
  });
  final double width, height, rotate;
  @override
  Widget build(BuildContext context) {
    // Decoration retired with the sticker look.
    return const SizedBox.shrink();
  }
}

/// Soft two-layer lift used by cards and sheets in place of outlines.
List<BoxShadow> paperCardShadow(BuildContext context) {
  final p = context.paper;
  return [
    BoxShadow(color: p.softShadow, blurRadius: 2, offset: const Offset(0, 1)),
    BoxShadow(color: p.softShadow, blurRadius: 20, offset: const Offset(0, 6)),
  ];
}

/// Label colour on an accent ([PaperColors.coralDeep]) fill: white in light
/// mode (5.8:1), near-black in dark mode where the accent is light (7.4:1).
Color paperOnAccent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF16121D)
    : Colors.white;

/// The one text-field look: a white field with a hairline edge and an accent
/// ring on focus. Labels sit in the soft ink, since in bold ink an empty
/// field's label read as a value already typed.
InputDecoration paperInputDecoration(
  BuildContext context, {
  String? labelText,
  String? hintText,
  Widget? prefixIcon,
  bool alignLabelWithHint = false,
  String? counterText,
}) {
  final p = context.paper;
  final radius = BorderRadius.circular(PaperRadii.button);
  OutlineInputBorder edge(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: color, width: width),
  );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    prefixIcon: prefixIcon,
    alignLabelWithHint: alignLabelWithHint,
    counterText: counterText,
    filled: true,
    fillColor: p.card,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    labelStyle: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w400),
    floatingLabelStyle: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w600),
    hintStyle: TextStyle(color: p.inkSoft.withValues(alpha: 0.6)),
    border: edge(p.cardEdge),
    enabledBorder: edge(p.cardEdge),
    focusedBorder: edge(p.coralDeep, 2),
  );
}
