import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shimmer/shimmer.dart';

const _period = Duration(milliseconds: 1500);
const _base = Color(0xFF1B1C20);
const _highlight = Color(0xFF2A2C31);
const _gradient = LinearGradient(
  colors: [_base, _base, _highlight, _base, _base],
  stops: [0.0, 0.35, 0.5, 0.65, 1.0],
);

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

Future<Uint8List> _render(
  WidgetTester tester,
  Widget tile,
  Duration elapsed,
) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox(width: 138, height: 190, child: tile),
        ),
      ),
    ),
  );
  await tester.pump(elapsed);
  final pixels = await _pixels(tester, key);
  await tester.pumpWidget(const SizedBox());
  return pixels;
}

void main() {
  for (final ms in [0, 200, 520, 750, 1100, 1400]) {
    testWidgets('sweep matches the masked shimmer at ${ms}ms', (tester) async {
      final elapsed = Duration(milliseconds: ms);
      final shimmer = await _render(
        tester,
        Shimmer(
          gradient: _gradient,
          period: _period,
          child: Container(color: _base, child: const SizedBox.expand()),
        ),
        elapsed,
      );
      final sweep = await _render(
        tester,
        const PlaceholderSweep(gradient: _gradient, period: _period),
        elapsed,
      );

      expect(sweep.length, shimmer.length);
      var maxDelta = 0;
      for (var i = 0; i < sweep.length; i++) {
        final d = (sweep[i] - shimmer[i]).abs();
        if (d > maxDelta) maxDelta = d;
      }
      expect(maxDelta, lessThanOrEqualTo(1));
    });
  }

  testWidgets('a disabled sweep shows the base tone', (tester) async {
    final shimmer = await _render(
      tester,
      Shimmer(
        gradient: _gradient,
        period: _period,
        enabled: false,
        child: Container(color: _base, child: const SizedBox.expand()),
      ),
      const Duration(milliseconds: 600),
    );
    final sweep = await _render(
      tester,
      const PlaceholderSweep(
        gradient: _gradient,
        period: _period,
        enabled: false,
      ),
      const Duration(milliseconds: 600),
    );
    expect(sweep, shimmer);
  });
}
