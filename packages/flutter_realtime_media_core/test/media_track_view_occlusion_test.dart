import 'package:flutter/material.dart';
import 'package:flutter_realtime_media_core/flutter_realtime_media_core.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeVideoTrack extends MediaVideoTrack {
  const _FakeVideoTrack(this.id);

  @override
  final String id;

  @override
  String get participantId => 'user-1';

  @override
  bool get isLocal => true;

  @override
  bool get isScreenShare => false;

  @override
  int get width => 640;

  @override
  int get height => 360;
}

class _TrackingRenderer extends MediaTrackRenderer {
  const _TrackingRenderer(this.events);
  final List<String> events;

  @override
  Widget buildView(BuildContext context, MediaVideoTrack track) =>
      _StatefulView(events: events, trackId: track.id);
}

class _StatefulView extends StatefulWidget {
  const _StatefulView({required this.events, required this.trackId});
  final List<String> events;
  final String trackId;

  @override
  State<_StatefulView> createState() => _StatefulViewState();
}

class _StatefulViewState extends State<_StatefulView> {
  @override
  void initState() {
    super.initState();
    widget.events.add('init:${widget.trackId}');
  }

  @override
  void dispose() {
    widget.events.add('dispose:${widget.trackId}');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text('video:${widget.trackId}');
}

void main() {
  testWidgets(
    'MediaPlatformViewOcclusion hides native track offstage without unmounting',
    (tester) async {
      final events = <String>[];
      const track = _FakeVideoTrack('tile-1');

      Widget harness(bool occluded) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaPlatformViewOcclusion(
          occluded: occluded,
          child: MediaTrackView(
            renderer: _TrackingRenderer(events),
            track: track,
            placeholder: const Text('paused-placeholder'),
          ),
        ),
      );

      await tester.pumpWidget(harness(false));
      expect(events, ['init:tile-1']);
      expect(find.text('video:tile-1'), findsOneWidget);
      expect(find.text('paused-placeholder'), findsNothing);

      await tester.pumpWidget(harness(true));
      expect(events, ['init:tile-1']);
      expect(find.text('video:tile-1'), findsNothing);
      expect(find.text('paused-placeholder'), findsOneWidget);

      await tester.pumpWidget(harness(false));
      expect(events, ['init:tile-1']);
      expect(find.text('video:tile-1'), findsOneWidget);
      expect(find.text('paused-placeholder'), findsNothing);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'Navigator dialogs hide video until the last modal closes without disposing the renderer',
    (tester) async {
      final events = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: [
                  MediaTrackView(
                    renderer: _TrackingRenderer(events),
                    track: const _FakeVideoTrack('tile-1'),
                    placeholder: const Text('paused-placeholder'),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (dialog) => AlertDialog(
                          title: const Text('Homework'),
                          actions: [
                            TextButton(
                              onPressed: () => showDialog<void>(
                                context: dialog,
                                builder: (nested) => AlertDialog(
                                  title: const Text('Details'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(nested),
                                      child: const Text('Close details'),
                                    ),
                                  ],
                                ),
                              ),
                              child: const Text('Open details'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(dialog),
                              child: const Text('Close homework'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text('Open homework'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('video:tile-1'), findsOneWidget);
      await tester.tap(find.text('Open homework'));
      await tester.pumpAndSettle();
      expect(find.text('Homework'), findsOneWidget);
      expect(find.text('video:tile-1'), findsNothing);
      expect(events, ['init:tile-1']);
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();
      expect(find.text('video:tile-1'), findsNothing);
      await tester.tap(find.text('Close details'));
      await tester.pumpAndSettle();
      expect(find.text('video:tile-1'), findsNothing);
      await tester.tap(find.text('Close homework'));
      await tester.pumpAndSettle();
      expect(find.text('video:tile-1'), findsOneWidget);
      expect(events, ['init:tile-1']);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.android,
    }),
  );
}
