import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_realtime_teaching_core/flutter_realtime_teaching_core.dart';
import 'package:flutter_realtime_teaching_ui/flutter_realtime_teaching_ui.dart';

class _Snapshot implements TeachingToolSnapshot {
  _Snapshot(this.canPublishTeachingTools)
    : tools = ClassroomToolsState(
        timer: ClassroomTimer(
          title: 'Shared timer',
          endsAt: DateTime.now().add(const Duration(minutes: 3)),
        ),
      );
  @override
  final ClassroomToolsState tools;
  @override
  final bool canPublishTeachingTools;
  @override
  List<ClassroomAttendance> get attendance => const [];
  @override
  List<TeachingParticipant> get teachingParticipants => const [];
}

class _Session implements TeachingToolSession {
  _Session(bool publisher) : state = _Snapshot(publisher);
  @override
  final TeachingToolSnapshot state;
  @override
  Stream<TeachingToolSnapshot> get states => const Stream.empty();
  @override
  Stream<Object> get errors => const Stream.empty();
  int stops = 0;
  Duration extendedBy = Duration.zero;
  @override
  Future<void> extendTimer(Duration duration) async {
    extendedBy += duration;
  }

  @override
  Future<void> stopTimer() async => stops++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'shared tools render and delegate without classroom dependencies',
    (tester) async {
      final publisher = _Session(true);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TeachingToolsPanel(session: publisher)),
        ),
      );
      await tester.pump();
      expect(find.text('Shared timer'), findsOneWidget);
      expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
      await tester.tap(find.text('+1 minute'));
      await tester.pump();
      expect(publisher.extendedBy, const Duration(minutes: 1));
      await tester.tap(find.byIcon(Icons.stop_circle_outlined));
      await tester.pump();
      expect(publisher.stops, 1);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TeachingToolsPanel(session: _Session(false))),
        ),
      );
      await tester.pump();
      expect(find.text('Shared timer'), findsOneWidget);
      expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('category filters keep the shared timer accessible', (
    tester,
  ) async {
    final session = _Session(false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TeachingToolsPanel(session: session)),
      ),
    );
    expect(find.text('Shared timer'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('teaching-filter-resources')));
    await tester.pump();
    expect(find.text('Shared timer'), findsNothing);
    expect(find.text('Nothing published yet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('teaching-filter-active')));
    await tester.pump();
    expect(find.text('Shared timer'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
