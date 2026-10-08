import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

class DesktopScrollPropagator extends StatelessWidget {
  final Widget child;
  final ScrollController childController;

  const DesktopScrollPropagator({
    super.key,
    required this.child,
    required this.childController,
  });

  ScrollPosition? _findParentVerticalScrollPosition(BuildContext context) {
    // 1. Fast check PrimaryScrollController if available
    final primaryController = PrimaryScrollController.maybeOf(context);
    if (primaryController != null && primaryController.hasClients) {
      try {
        final pos = primaryController.position;
        if (pos.axis == Axis.vertical) {
          return pos;
        }
      } catch (_) {}
    }

    // 2. Check Scrollable.maybeOf(context)
    final scrollableState = Scrollable.maybeOf(context);
    if (scrollableState != null) {
      try {
        final pos = scrollableState.position;
        if (pos.axis == Axis.vertical &&
            !(childController.hasClients &&
                childController.positions.contains(pos))) {
          return pos;
        }
      } catch (_) {}
    }

    // 3. Walk up ancestor elements to find nearest vertical Scrollable
    ScrollPosition? result;
    context.visitAncestorElements((element) {
      if (element.widget is Scrollable) {
        final widget = element.widget as Scrollable;
        if (widget.axisDirection == AxisDirection.up ||
            widget.axisDirection == AxisDirection.down) {
          final state = (element is StatefulElement) ? element.state : null;
          if (state is ScrollableState) {
            try {
              final pos = state.position;
              if (childController.hasClients &&
                  childController.positions.contains(pos)) {
                return true; // Still our child, continue searching
              }
              result = pos;
              return false; // Found nearest vertical ancestor
            } catch (_) {}
          }
        }
      }
      return true;
    });

    return result;
  }

  void _propagateToParent(ScrollPosition? parent, double delta) {
    if (parent == null || !parent.hasContentDimensions) return;
    final target = (parent.pixels + delta)
        .clamp(parent.minScrollExtent, parent.maxScrollExtent);
    if ((target - parent.pixels).abs() > 0.5) {
      try {
        parent.animateTo(
          target,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
        );
      } catch (_) {
        try {
          parent.pointerScroll(delta);
        } catch (_) {
          parent.jumpTo(target);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: (pointerSignal) {
        if (pointerSignal is! PointerScrollEvent) return;

        final delta = pointerSignal.scrollDelta.dy;
        if (delta == 0) return;

        final parentPosition = _findParentVerticalScrollPosition(context);
        if (parentPosition == null) return;

        if (!childController.hasClients) {
          _propagateToParent(parentPosition, delta);
          return;
        }

        ScrollPosition? childPosition;
        try {
          childPosition = childController.position;
        } catch (_) {
          if (childController.positions.isNotEmpty) {
            childPosition = childController.positions.first;
          }
        }

        if (childPosition == null || !childPosition.hasContentDimensions) {
          _propagateToParent(parentPosition, delta);
          return;
        }

        final maxScroll = childPosition.maxScrollExtent;
        final minScroll = childPosition.minScrollExtent;
        if (maxScroll <= minScroll + 2.0) {
          _propagateToParent(parentPosition, delta);
          return;
        }

        if (delta > 0) {
          // Scrolling down
          final availableInner = (maxScroll - childPosition.pixels)
              .clamp(0.0, double.infinity);
          if (availableInner <= 2.0) {
            _propagateToParent(parentPosition, delta);
          } else if (delta > availableInner) {
            final remainder = delta - availableInner;
            _propagateToParent(parentPosition, remainder);
          }
        } else {
          // Scrolling up (delta < 0)
          final availableInner = (childPosition.pixels - minScroll)
              .clamp(0.0, double.infinity);
          if (availableInner <= 2.0) {
            _propagateToParent(parentPosition, delta);
          } else if (-delta > availableInner) {
            final remainder = delta + availableInner;
            _propagateToParent(parentPosition, remainder);
          }
        }
      },
      child: child,
    );
  }
}
