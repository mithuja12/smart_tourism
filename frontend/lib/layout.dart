// layout.dart
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'theme.dart';

/// Whether there is room for two columns.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// The space beside the content. It only grows on very wide windows, where
/// rows would otherwise become hard to follow.
double pageGutter(BuildContext context) => isWide(context)
    ? math.max(40, (MediaQuery.sizeOf(context).width - 1520) / 2)
    : 20;

class PageWidth extends StatelessWidget {
  final Widget child;

  const PageWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: pageGutter(context)),
        child: child,
      );
}

/// A bordered surface that groups related content.
class Panel extends StatelessWidget {
  final Widget child;
  final Color? borderColor;

  const Panel({super.key, required this.child, this.borderColor});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor ?? context.colors.border),
        ),
        // Lets list tiles inside draw their ink on top of the panel.
        child: Material(type: MaterialType.transparency, child: child),
      );
}

/// Lays [children] out in equal columns, with rows of equal height.
class EvenGrid extends StatelessWidget {
  final int columns;
  final double gap;
  final List<Widget> children;

  const EvenGrid({
    super.key,
    required this.columns,
    this.gap = 20,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < children.length; i += columns)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + columns; j++) ...[
                      if (j > i) SizedBox(width: gap),
                      Expanded(
                        child: j < children.length
                            ? children[j]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
}
