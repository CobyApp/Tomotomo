import 'package:flutter/material.dart';
import '../app_tokens.dart';
import 'paper_tokens.dart';
import 'paper_loading.dart';
import 'paper_widgets.dart';

/// PAPER-CARTOON loading state: cute bouncing coral dots (chat "typing" feel).
/// Mirrors [AppLoadingBody]'s (no-arg) public API.
class PaperLoadingBody extends StatelessWidget {
  const PaperLoadingBody({super.key});

  @override
  Widget build(BuildContext context) => const PaperLoadingBodyDots();
}

/// PAPER-CARTOON error state. Mirrors [AppErrorBody]'s public API
/// ([message], [onRetry], [retryLabel]).
class PaperErrorBody extends StatelessWidget {
  const PaperErrorBody({
    super.key,
    required this.message,
    required this.onRetry,
    required this.retryLabel,
  });

  final String message;
  final VoidCallback onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.pageH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.stampBlue,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 34,
                color: p.coralDeep,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(height: 1.45, color: p.ink),
            ),
            const SizedBox(height: 20),
            PaperButton(
              icon: Icons.refresh_rounded,
              label: retryLabel,
              onPressed: onRetry,
              expand: false,
            ),
          ],
        ),
      ),
    );
  }
}

/// PAPER-CARTOON empty state. Mirrors [AppEmptyState]'s public API
/// ([icon], [title], [subtitle], [emoji]).
class PaperEmptyState extends StatelessWidget {
  const PaperEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.emoji,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? emoji;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.stampBlue,
              ),
              child: Center(
                child: emoji != null
                    ? Text(emoji!, style: const TextStyle(fontSize: 38))
                    : Icon(icon, size: 36, color: p.coralDeep),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: p.inkSoft, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
