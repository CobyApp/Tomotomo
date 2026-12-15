import 'package:flutter/material.dart';
import '../app_tokens.dart';
import 'paper_tokens.dart';
import 'paper_wordmark.dart';

/// PAPER-CARTOON page layout: [title], [subtitle], [body], [actions],
/// [bottom], [floatingActionButton], [transparentBackground],
/// [actions], plus an additive [useWordmark] flag for the app root
/// screen. Renders the paper background with a subtle dotted grain overlay
/// and a cute display / [PaperWordmark] app-bar title.
class PaperScaffold extends StatelessWidget {
  const PaperScaffold({
    super.key,
    required this.title,
    this.subtitle,
    required this.body,
    this.actions,
    this.bottom,
    this.floatingActionButton,
    this.transparentBackground = true,
    this.useWordmark = false,
    this.showBackground = true,
  });

  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget>? actions;

  final PreferredSizeWidget? bottom;
  final Widget? floatingActionButton;
  final bool transparentBackground;

  /// When true, renders [title] via [PaperWordmark] (app root). Sub-screens
  /// use a plain cute display title.
  final bool useWordmark;

  /// When false, skips the [PaperBackground] wrapper so a shared ancestor (e.g.
  /// the main shell) can own one continuous gradient behind several tabs —
  /// avoiding a seam where an inset per-tab gradient meets the shell strip.
  final bool showBackground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.paper;
    final hasSubtitle = subtitle != null && subtitle!.trim().isNotEmpty;

    final mergedActions = <Widget>[...?actions];

    final titleWidget = useWordmark
        ? PaperWordmark(title, fontSize: hasSubtitle ? 22 : 24)
        : Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 20,
              color: p.ink,
            ),
          );

    final titleColumn = hasSubtitle
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              titleWidget,
              const SizedBox(height: 2),
              Text(
                subtitle!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: p.inkSoft,
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                  height: 1.25,
                ),
              ),
            ],
          )
        : titleWidget;

    final scaffold = Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        toolbarHeight: hasSubtitle ? 68 : 56,
        // Next to a back button the title sits close, as in the platform's own
        // bars; a root screen's title lines up with the page content.
        titleSpacing: ModalRoute.of(context)?.canPop ?? false
            ? 4
            : AppSpacing.pageH,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        backgroundColor: Colors.transparent,
        foregroundColor: p.ink,
        title: titleColumn,
        centerTitle: false,
        actions: mergedActions.isEmpty
            ? null
            : [...mergedActions, const SizedBox(width: 8)],
        bottom: bottom,
      ),
      floatingActionButton: floatingActionButton,
      body: transparentBackground
          ? body
          : ColoredBox(color: p.paperBg, child: body),
    );
    if (!showBackground) return scaffold;
    return PaperBackground(child: scaffold);
  }
}

/// The app's signature backdrop — pastel diagonal gradient + faint floating
/// star/heart deco. Shared by [PaperScaffold] and the default chat room so
/// every screen sits on exactly the same surface.
class PaperBackground extends StatelessWidget {
  const PaperBackground({super.key, this.child, this.showDeco = true});

  final Widget? child;
  final bool showDeco;

  @override
  Widget build(BuildContext context) {
    // Soft minimal: one flat ground colour. The floating star/heart layer is
    // retired; [showDeco] is kept for API compatibility and ignored.
    final p = context.paper;
    return ColoredBox(
      color: p.paperBg,
      child: child ?? const SizedBox.expand(),
    );
  }
}
