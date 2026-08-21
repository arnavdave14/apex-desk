import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

class DesktopScrollPropagator extends StatelessWidget {
  final Widget child;
  final ScrollController childController;

  const DesktopScrollPropagator({
    super.key,
    required this.child,
    required this.childController,
  });

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (pointerSignal) {
        if (pointerSignal is PointerScrollEvent) {
          if (childController.hasClients) {
            final offset = pointerSignal.scrollDelta.dy;
            childController.position.moveTo(
              childController.offset + offset,
            );
          }
        }
      },
      child: child,
    );
  }
}
