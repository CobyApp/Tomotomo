import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A word with its reading set above it (furigana), for use in a
/// [WidgetSpan] aligned to [PlaceholderAlignment.baseline].
///
/// The word, not the reading, sits on the line: a Column takes its baseline
/// from its first child that has one, so with the reading first the reading
/// landed on the line and the kanji dropped below it. The reading is wrapped
/// so it reports no baseline, which makes the Column use the word's.
class RubyWord extends StatelessWidget {
  const RubyWord({
    super.key,
    required this.text,
    required this.ruby,
    required this.style,
    required this.rubyStyle,
  });

  final String text;
  final String ruby;
  final TextStyle style;
  final TextStyle rubyStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _NoBaseline(child: Text(ruby, style: rubyStyle, maxLines: 1)),
        Text(text, style: style, maxLines: 1),
      ],
    );
  }
}

/// Lays out [child] as is but reports no baseline to its parent.
class _NoBaseline extends SingleChildRenderObjectWidget {
  const _NoBaseline({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderNoBaseline();
}

class _RenderNoBaseline extends RenderProxyBox {
  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => null;
}
