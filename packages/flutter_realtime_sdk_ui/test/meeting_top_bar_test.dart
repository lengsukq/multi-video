import 'package:flutter/material.dart';
import 'package:flutter_realtime_sdk_ui/flutter_realtime_sdk_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('trailing header actions have a consistent gap', (tester) async {
    for (final size in [const Size(390, 844), const Size(1280, 800)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          theme: RealtimeUiTheme.light(),
          home: Scaffold(
            body: RealtimeMeetingTopBar(
              title: 'Room',
              trailingActions: [
                IconButton.outlined(
                  key: const ValueKey('audience'),
                  onPressed: () {},
                  icon: const Icon(Icons.people_outline_rounded),
                ),
                FilledButton.icon(
                  key: const ValueKey('end-live'),
                  onPressed: () {},
                  icon: const Icon(Icons.call_end),
                  label: const Text('End live'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final audience = tester.getRect(find.byKey(const ValueKey('audience')));
      final end = tester.getRect(find.byKey(const ValueKey('end-live')));
      expect(end.left - audience.right, size.width < 600 ? 6 : 10);
      expect(tester.takeException(), isNull);
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
    'compact room status stays with the title while exit stays trailing',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      for (final width in [320.0, 390.0, 520.0, 600.0]) {
        for (final scale in [1.0, 2.0]) {
          tester.view.physicalSize = Size(width, 700);
          await tester.pumpWidget(
            MaterialApp(
              theme: RealtimeUiTheme.light(),
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: RealtimeMeetingTopBar(
                    compact: true,
                    title: '488156',
                    statusWidgets: const [
                      Text('00:04', key: ValueKey('status')),
                    ],
                    trailingActions: [
                      IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.tune),
                      ),
                      IconButton.filled(
                        onPressed: () {},
                        icon: const Icon(Icons.call_end, key: ValueKey('exit')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(
            tester.getTopLeft(find.byKey(const ValueKey('status'))).dx,
            lessThan(width / 2),
          );
          expect(
            tester.getCenter(find.byKey(const ValueKey('exit'))).dx,
            greaterThan(width / 2),
          );
          expect(tester.takeException(), isNull, reason: '$width at $scale');
        }
      }
    },
  );

  testWidgets('roomy header keeps the 56 pt bar and brand divider', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: RealtimeUiTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              RealtimeMeetingTopBar(
                title: 'Quadratics: finding the roots',
                subtitle: 'Algebra II',
                brand: Text(
                  'Tandem',
                  key: const ValueKey('brand'),
                  style: RealtimeUiTheme.light().textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final bar = tester.getRect(find.byType(RealtimeMeetingTopBar));
    expect(bar.height, inInclusiveRange(56, 90));
    final brand = tester.getRect(find.byKey(const ValueKey('brand')));
    final title = tester.getRect(find.text('Quadratics: finding the roots'));
    expect(title.left, greaterThan(brand.right));
    expect(tester.takeException(), isNull);
  });
}
