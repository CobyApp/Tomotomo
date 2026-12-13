import 'package:flutter/material.dart';
import 'paper_theme.dart';
import 'paper_tokens.dart';

/// The app wordmark: the name in the accent colour, set like a heading.
class PaperWordmark extends StatelessWidget {
  const PaperWordmark(this.text, {super.key, this.fontSize = 24});

  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    // Plain accent wordmark: one colour, no gradient or offset ghost.
    return Text(
      text,
      style: cuteDisplay(
        fontSize: fontSize * 0.8,
        fontWeight: FontWeight.w700,
        color: p.coralDeep,
      ),
    );
  }
}
