import 'package:flutter/material.dart';
import '../../../presentation/locale/l10n_context.dart';
import 'paper_tokens.dart';

/// Shows a rounded modal bottom sheet with a grab
/// handle and an explicit close button. Capped to 90% height, dismissible by
/// drag, close button, or tapping the scrim — so it's always easy to get out.
Future<T?> showPaperSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    builder: (sheetContext) {
      final p = sheetContext.paper;
      final maxH = MediaQuery.of(sheetContext).size.height * 0.9;
      // The card runs to the screen's bottom edge; the home-indicator inset
      // goes inside it, so no strip of scrim shows below the sheet.
      final bottomInset = MediaQuery.of(sheetContext).viewPadding.bottom;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: Container(
          width: double.infinity,
          constraints: BoxConstraints(maxHeight: maxH),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Handle + close row.
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 2),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: p.cardEdge,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: Icon(Icons.close_rounded, color: p.inkSoft),
                        tooltip: sheetContext.tr('close'),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(child: builder(sheetContext)),
              SizedBox(height: bottomInset > 0 ? bottomInset : 12),
            ],
          ),
        ),
      );
    },
  );
}

/// One row of an action menu inside [showPaperSheet]: icon, label, and an
/// optional [destructive] red for actions that cannot be undone.
class PaperSheetAction extends StatelessWidget {
  const PaperSheetAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final color = destructive ? Theme.of(context).colorScheme.error : p.ink;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: destructive ? color.withValues(alpha: 0.1) : p.stampBlue,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 20,
                color: destructive ? color : p.coralDeep,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
