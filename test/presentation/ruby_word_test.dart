import 'package:aichat/presentation/chat/widgets/ruby_word.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the word, not its reading, sits on the line', (tester) async {
    // The reading used to take the line and push the kanji below it.
    const style = TextStyle(fontSize: 20, height: 1.2);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text.rich(
              TextSpan(
                style: style.copyWith(height: 2.1),
                children: const [
                  TextSpan(text: 'えー！'),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: RubyWord(
                      text: '映画',
                      ruby: 'えいが',
                      style: style,
                      rubyStyle: TextStyle(fontSize: 10, height: 1.1),
                    ),
                  ),
                  TextSpan(text: '！'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final word = tester.getRect(find.text('映画'));
    final reading = tester.getRect(find.text('えいが'));

    // The kanji sits level with the plain text around it: same font size,
    // so their glyph boxes share a centre when they share a baseline.
    final line = tester.renderObject<RenderParagraph>(
      find.byType(RichText).first,
    );
    final plain = line
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 3),
        )
        .first
        .toRect()
        .shift(line.localToGlobal(Offset.zero));
    expect(word.center.dy, moreOrLessEquals(plain.center.dy, epsilon: 2));

    // And the reading sits above it.
    expect(reading.bottom, lessThanOrEqualTo(word.top + 0.5));
  });
}
