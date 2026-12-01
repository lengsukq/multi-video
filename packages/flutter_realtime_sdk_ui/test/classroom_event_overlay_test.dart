import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_realtime_sdk_ui/flutter_realtime_sdk_ui.dart';

void main() {
  testWidgets('external message entry preserves unread and opens history', (
    tester,
  ) async {
    final repo = _TestRepository()..role = ClassroomRole.student;
    final session = ClassroomSession(
      repo,
      pollInterval: const Duration(hours: 1),
    );
    final center = RealtimeRoomMessageCenterController();
    await session.start();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ValueListenableBuilder<int>(
                valueListenable: center,
                builder: (_, unread, _) => TextButton(
                  onPressed: center.open,
                  child: Text('Messages $unread'),
                ),
              ),
              Expanded(
                child: RealtimeRoomEventOverlay(
                  classroom: session,
                  messageCenter: center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('classroom-event-center')), findsNothing);
    repo.notices.add(
      ClassroomNotice(
        id: 'new',
        kind: 'announcement',
        text: 'New notice',
        createdAt: DateTime.now(),
      ),
    );
    repo.revision++;
    await session.refresh();
    await tester.pump();
    expect(find.text('Messages 1'), findsOneWidget);
    await tester.tap(find.text('Messages 1'));
    await tester.pumpAndSettle();
    expect(center.value, 0);
    expect(find.byType(Dialog), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    center.dispose();
    await session.dispose();
  });

  for (final configuration in [
    (const Size(320, 640), 1.0),
    (const Size(393, 873), 1.3),
    (const Size(640, 360), 1.0),
    (const Size(800, 1024), 1.0),
    (const Size(1280, 800), 1.0),
    (const Size(320, 640), 2.0),
  ]) {
    testWidgets(
      'classroom message center fits ${configuration.$1} at ${configuration.$2}x and shows focused poll once',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = configuration.$1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final repo = _TestRepository()..role = ClassroomRole.student;
        final session = ClassroomSession(
          repo,
          pollInterval: const Duration(hours: 1),
        );
        await session.start();
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(configuration.$2)),
              child: child!,
            ),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: RealtimeClassroomEventOverlay(classroom: session),
              ),
            ),
          ),
        );
        repo.activities.add(
          ClassroomActivity(
            id: 'focused-poll',
            kind: ClassroomActivityKind.poll,
            title: 'Satisfaction poll',
            options: const [
              'Very satisfied with the classroom interaction and teaching materials',
              'Satisfied',
              'Neutral',
              'Dissatisfied',
            ],
            closed: false,
            responseCount: 123456,
          ),
        );
        repo.revision++;
        await session.refresh();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Activity published: Satisfaction poll'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('focused-poll')), findsOneWidget);
        expect(find.text('Satisfaction poll'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await session.dispose();
      },
    );
  }

  testWidgets('student sees every announcement from a batch and poll close', (
    tester,
  ) async {
    final repo = _TestRepository()..role = ClassroomRole.student;
    final session = ClassroomSession(
      repo,
      pollInterval: const Duration(hours: 1),
    );
    await session.start();
    await tester.pumpWidget(_app(session));
    final now = DateTime.now();
    repo.notices.addAll([
      ClassroomNotice(
        id: 'first',
        kind: 'announcement',
        text: 'First',
        createdAt: now,
      ),
      ClassroomNotice(
        id: 'second',
        kind: 'focus',
        text: 'Second',
        createdAt: now,
      ),
    ]);
    repo.revision++;
    await session.refresh();
    await tester.pump();
    expect(find.text('Announcement: First'), findsOneWidget);
    expect(find.text('Announcement: Second'), findsOneWidget);

    repo.activities.add(
      ClassroomActivity(
        id: 'poll1',
        kind: ClassroomActivityKind.poll,
        title: 'Poll',
        options: ['Yes', 'No'],
        closed: false,
      ),
    );
    repo.revision++;
    await session.refresh();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Activity published: Poll'), findsOneWidget);

    repo.activities[0] = ClassroomActivity(
      id: 'poll1',
      kind: ClassroomActivityKind.poll,
      title: 'Poll',
      options: ['Yes', 'No'],
      closed: true,
    );
    repo.revision++;
    await session.refresh();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Activity closed: Poll'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await session.dispose();
  });

  testWidgets(
    'a published note opens the shared history and stays accessible after its toast',
    (tester) async {
      final repo = _TestRepository()..role = ClassroomRole.student;
      final session = ClassroomSession(
        repo,
        pollInterval: const Duration(hours: 1),
      );
      await session.start();
      await tester.pumpWidget(_app(session));
      repo.notes.add(
        ClassroomNote(
          id: 'public-note',
          text: 'Review quadratic equations',
          kind: ClassroomNoteKind.note,
          authorUserId: 'teacher',
          createdAt: DateTime.utc(2026),
          elapsedSeconds: 100,
          isPublic: true,
        ),
      );
      repo.revision++;
      await session.refresh();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lesson note published'));
      await tester.pumpAndSettle();
      expect(find.text('Review quadratic equations'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 12));
      expect(find.text('Lesson note published'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('classroom-event-center')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shared notes'));
      await tester.pumpAndSettle();
      expect(find.text('Review quadratic equations'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await session.dispose();
    },
  );

  testWidgets(
    'student timer is read-only and expired timers do not cover the stage',
    (tester) async {
      final repo = _TestRepository()
        ..role = ClassroomRole.student
        ..timer = ClassroomTimer(
          title: 'Exercise',
          endsAt: DateTime.now().add(const Duration(minutes: 1)),
        );
      final session = ClassroomSession(
        repo,
        pollInterval: const Duration(hours: 1),
      );
      await session.start();
      await tester.pumpWidget(_app(session));
      expect(
        find.byKey(const ValueKey('classroom-overlay-stop-timer')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('classroom-overlay-extend-timer')),
        findsNothing,
      );
      expect(find.byKey(const Key('classroom-shared-timer')), findsOneWidget);
      repo.timer = ClassroomTimer(
        title: 'Exercise',
        endsAt: DateTime.now().subtract(const Duration(seconds: 1)),
      );
      repo.revision++;
      await session.refresh();
      await tester.pump();
      expect(find.byKey(const Key('classroom-shared-timer')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await session.dispose();
    },
  );

  testWidgets('student gets a microphone reminder after speaking grant', (
    tester,
  ) async {
    final repo = _TestRepository()..role = ClassroomRole.student;
    final session = ClassroomSession(
      repo,
      pollInterval: const Duration(hours: 1),
    );
    await session.start();
    await tester.pumpWidget(_app(session));

    repo.canSpeak = true;
    repo.revision++;
    await session.refresh();
    await tester.pumpAndSettle();
    expect(
      find.text('Teacher allowed you to speak. Turn on your microphone.'),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await session.dispose();
  });

  testWidgets('renders named hand-raise events only after initial state', (
    tester,
  ) async {
    final repo = _TestRepository();
    final session = ClassroomSession(
      repo,
      pollInterval: const Duration(hours: 1),
    );
    await session.start();
    await tester.pumpWidget(_app(session));
    expect(find.byType(Card), findsNothing);

    await session.raiseHand();
    await tester.pumpAndSettle();
    expect(find.text('Student raised a hand'), findsOneWidget);

    await session.lowerHand();
    await tester.pumpAndSettle();
    expect(find.text('Student lowered a hand'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await session.dispose();
  });

  testWidgets(
    'homework notifications and timer are visible outside tools panel',
    (tester) async {
      final repo = _TestRepository();
      final session = ClassroomSession(
        repo,
        pollInterval: const Duration(hours: 1),
      );
      await session.start();
      await tester.pumpWidget(_app(session));

      await session.publishHomework(title: 'Exercises', instructions: '1-5');
      await tester.pumpAndSettle();
      expect(find.text('Homework published: Exercises'), findsOneWidget);

      await session.startTimer(
        title: 'Break',
        duration: const Duration(minutes: 2),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('classroom-shared-timer')), findsOneWidget);
      expect(find.text('Break'), findsOneWidget);
      expect(find.text('Timer started: Break'), findsOneWidget);

      final initialEnd = repo.timer!.endsAt;
      await tester.tap(
        find.byKey(const ValueKey('classroom-overlay-extend-timer')),
      );
      await tester.pumpAndSettle();
      expect(repo.timer!.endsAt, initialEnd.add(const Duration(minutes: 1)));
      await tester.tap(
        find.byKey(const ValueKey('classroom-overlay-stop-timer')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('classroom-shared-timer')), findsNothing);
      expect(find.text('Classroom timer stopped'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await session.dispose();
    },
  );

  testWidgets('late joiners see timer without replaying old notifications', (
    tester,
  ) async {
    final repo = _TestRepository()
      ..timer = ClassroomTimer(
        title: 'Exam',
        endsAt: DateTime.now().add(const Duration(minutes: 8)),
      );
    final session = ClassroomSession(
      repo,
      pollInterval: const Duration(hours: 1),
    );
    await session.start();
    await tester.pumpWidget(_app(session));
    expect(find.text('Exam'), findsOneWidget);
    expect(find.byType(Card), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await session.dispose();
  });
}

Widget _app(ClassroomSession classroom) => MaterialApp(
  home: Scaffold(
    body: Align(
      alignment: Alignment.topCenter,
      child: RealtimeClassroomEventOverlay(classroom: classroom),
    ),
  ),
);

class _TestRepository implements ClassroomRepository {
  bool raised = false;
  bool canSpeak = false;
  ClassroomRole role = ClassroomRole.teacher;
  int revision = 0;
  ClassroomTimer? timer;
  final List<ClassroomHomework> homework = [];
  final List<ClassroomNotice> notices = [];
  final List<ClassroomActivity> activities = [];
  final List<ClassroomNote> notes = [];

  ClassroomState _snapshot() => ClassroomState(
    roomCode: 'test-room',
    role: role,
    selfUserId: role == ClassroomRole.teacher ? 'teacher' : 'student-1',
    revision: revision,
    students: [
      ClassroomStudent(
        userId: 'student-1',
        participantId: 'student-1',
        displayName: 'Student',
        online: true,
        handRaised: raised,
        canSpeak: canSpeak,
      ),
    ],
    questions: const [],
    stats: const ClassroomStats(),
    notes: notes,
    tools: ClassroomToolsState(
      notices: notices,
      homework: homework,
      activities: activities,
      timer: timer,
    ),
  );

  @override
  Future<ClassroomState> snapshot() async => _snapshot();

  @override
  Future<ClassroomState> action(ClassroomCommand command) async {
    revision++;
    if (command.action == ClassroomAction.handRaise) raised = true;
    if (command.action == ClassroomAction.handLower) raised = false;
    if (command.tool == ClassroomToolAction.homeworkPublish.wireName) {
      homework.add(
        ClassroomHomework(
          id: 'homework-${homework.length}',
          title: command.payload['title']! as String,
          instructions: command.payload['instructions']! as String,
        ),
      );
    }
    if (command.tool == ClassroomToolAction.timerStart.wireName) {
      timer = ClassroomTimer(
        title: command.payload['title']! as String,
        endsAt: DateTime.now().add(
          Duration(seconds: command.payload['seconds']! as int),
        ),
      );
    }
    if (command.tool == ClassroomToolAction.timerStop.wireName) timer = null;
    if (command.tool == ClassroomToolAction.timerExtend.wireName) {
      timer = ClassroomTimer(
        title: timer!.title,
        endsAt: timer!.endsAt.add(
          Duration(seconds: command.payload['seconds']! as int),
        ),
      );
    }
    return _snapshot();
  }

  @override
  void close() {}
}
