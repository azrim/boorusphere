import 'package:flutter/gestures.dart';

/// Horizontal drag recognizer that rejects itself the moment a 2nd pointer
/// arrives. This prevents pinch-to-zoom from racing with horizontal drag
/// recognition: [InteractiveViewer]'s [ScaleGestureRecognizer] wins
/// uncontested when two fingers are down.
///
/// The default [HorizontalDragGestureRecognizer] tracks all incoming
/// pointers and decides whether to claim based on dominant motion, which
/// can race with scale recognition during a pinch that includes any
/// horizontal component, leaving the user unable to zoom. See
/// [SinglePointerVerticalDragRecognizer], the vertical sibling this mirrors.
class SinglePointerHorizontalDragRecognizer
    extends HorizontalDragGestureRecognizer {
  SinglePointerHorizontalDragRecognizer({super.debugOwner});

  final Set<int> _activePointers = <int>{};

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _activePointers.add(event.pointer);
    if (_activePointers.length > 1) {
      // Multi-touch: yield to [InteractiveViewer]'s scale recognizer.
      //
      // The new pointer is dropped from the local set before resolving: it
      // was never tracked, so no up/cancel event is routed back to this
      // recognizer and leaving it in the set would leak it into the next
      // gesture, silently self-rejecting every later single-finger drag.
      // Pointer 1 (the one in the arena) is cleaned up via [rejectGesture] /
      // [didStopTrackingLastPointer] as usual.
      _activePointers.remove(event.pointer);
      resolve(GestureDisposition.rejected);
      return;
    }
    super.addAllowedPointer(event);
  }

  @override
  void rejectGesture(int pointer) {
    _activePointers.remove(pointer);
    super.rejectGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _activePointers.remove(pointer);
    super.didStopTrackingLastPointer(pointer);
  }

  @override
  String get debugDescription => 'single_pointer_horizontal_drag';
}
