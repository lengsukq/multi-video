import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_realtime_design_ui/flutter_realtime_design_ui.dart';
import 'package:flutter_realtime_classroom_core/flutter_realtime_classroom_core.dart';
import 'package:flutter_realtime_classroom_ui/flutter_realtime_classroom_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_realtime_classroom_ui/src/classroom_time_picker.dart';

class Repository implements ClassroomRepository {
  Repository(this.teacher);
  final bool teacher;
  bool fail = false;
  final calls = <(String, Map<String, dynamic>)>[];
  @override
  Future<ClassroomState> snapshot() async => ClassroomState(
    roomCode: 'room1',
    selfUserId: teacher ? 'teacher' : 'alice',
    role: teacher ? ClassroomRole.teacher : ClassroomRole.student,
    revision: 1,
    students: const [],
    questions: const [],
    stats: const ClassroomStats(),
    tools: ClassroomToolsState(
      annotation: AnnotationCanvas(
        canvasId: 'c1',
        sourceKey: 'share1',
        participantId: 'teacher1',
      ),
      activities: [
        ClassroomActivity(
          id: 'quiz1',
          kind: ClassroomActivityKind.quiz,
          title: '2+2?',
          options: const ['3', '4'],
          closed: false,
        ),
      ],
    ),
  );
  @override
  Future<ClassroomState> action(ClassroomCommand command) {
    final type = command.wireName;
    final data = command.toWireData();
    calls.add((
      type,
      Map<String, dynamic>.from(jsonDecode(data['payload'] ?? '{}') as Map),
    ));
    if (fail) {
      throw const RealtimeException(
        code: RealtimeErrorCode.serverError,
        message: 'Publish failed',
      );
    }
    return snapshot();
  }

  @override
  void close() {}
}

void main() {
  for (final configuration in [
    (const Size(320, 640), 1.3),
    (const Size(640, 360), 1.0),
    (const Size(320, 640), 2.0),
  ]) {
    testWidgets(
      'all classroom publish dialogs fit ${configuration.$1} at ${configuration.$2}x',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = configuration.$1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final session = ClassroomSession(
          Repository(true),
          pollInterval: const Duration(hours: 1),
        );
        await session.start();
        for (final kind in ClassroomToolKind.values) {
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(configuration.$2)),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (dialog) => ClassroomPublishToolDialog(
                          kind: kind,
                          classroom: session,
                          strings: ClassroomStrings.of(dialog),
                        ),
                      ),
                      child: const Text('Open test dialog'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open test dialog'));
          await tester.pumpAndSettle();
          expect(find.byType(RealtimeGlassDialog), findsOneWidget);
          expect(tester.takeException(), isNull, reason: kind.name);
          if (kind == ClassroomToolKind.timer) {
            final custom = find.byKey(
              const ValueKey('classroom-duration-custom'),
            );
            await tester.ensureVisible(custom);
            await tester.tap(custom);
            await tester.pumpAndSettle();
            expect(find.byType(AlertDialog), findsOneWidget);
            expect(tester.takeException(), isNull, reason: 'custom timer');
            await tester.tap(find.text('Confirm'));
            await tester.pumpAndSettle();
          }
          final cancel = find.text('Cancel').last;
          await tester.ensureVisible(cancel);
          await tester.tap(cancel);
          await tester.pumpAndSettle();
          expect(find.byType(RealtimeGlassDialog), findsNothing);
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await session.dispose();
      },
    );
  }

  test(
    'future minutes excludes past dates, past minutes and midnight overflow',
    () {
      final now = DateTime(2026, 11, 30, 15, 32, 10);
      expect(classroomFutureMinutes(DateTime(2026, 11, 29), now), isEmpty);
      final today = classroomFutureMinutes(DateTime(2026, 11, 30), now);
      expect(today.first, DateTime(2026, 11, 30, 15, 33));
      expect(today.last, DateTime(2026, 11, 30, 23, 59));
      expect(classroomFutureMinutes(DateTime(2026, 12, 1), now).length, 1440);
      expect(
        classroomFutureMinutes(now, DateTime(2026, 11, 30, 23, 59)),
        isEmpty,
      );
    },
  );

  testWidgets(
    'homework uses calendar and future time selection, then publishes a UTC deadline',
    (tester) async {
      final repo = Repository(true);
      final session = ClassroomSession(
        repo,
        pollInterval: const Duration(hours: 1),
      );
      await session.start();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ClassroomToolsPanel(classroom: session)),
        ),
      );
      await tester.tap(find.text('Homework'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
      await tester.enterText(find.byType(TextField).at(0), 'Practice');
      await tester.enterText(find.byType(TextField).at(1), 'Read chapter 1');
      await tester.tap(find.byKey(const ValueKey('classroom-homework-due')));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('classroom-due-hour')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('classroom-due-minute')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('classroom-due-confirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      final due = DateTime.parse(repo.calls.single.$2['dueAt'] as String);
      expect(due.isUtc, isTrue);
      expect(due.isAfter(DateTime.now()), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await session.dispose();
    },
  );

  testWidgets(
    'timer presets and poll templates publish without manual numeric or options entry',
    (tester) async {
      final repo = Repository(true);
      final session = ClassroomSession(
        repo,
        pollInterval: const Duration(hours: 1),
      );
      await session.start();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ClassroomToolsPanel(classroom: session)),
        ),
      );
      await tester.tap(find.text('Timer'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Exercise');
      await tester.tap(find.byKey(const ValueKey('classroom-duration-10')));
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(repo.calls.single.$2['seconds'], 600);
      await tester.tap(find.text('Poll'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Ready?');
      await tester.tap(find.text('Yes / No'));
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(repo.calls.last.$2['options'], ['Yes', 'No']);
      await tester.pumpWidget(const SizedBox.shrink());
      await session.dispose();
    },
  );

  testWidgets('poll choices can be edited individually and published', (
    tester,
  ) async {
    final repo = Repository(true);
    final session = ClassroomSession(
      repo,
      pollInterval: const Duration(hours: 1),
    );
    await session.start();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ClassroomToolsPanel(classroom: session)),
      ),
    );
    await tester.tap(find.text('Poll'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Preferred schedule?');
    await tester.tap(find.text('Edit choices individually'));
    await tester.pumpAndSettle();
    final editor = find.byType(AlertDialog);
    final fields = find.descendant(
      of: editor,
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), 'Morning');
    await tester.enterText(fields.at(1), 'Afternoon');
    await tester.tap(find.text('Add choice'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), 'Evening');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();
    expect(repo.calls.single.$2['options'], [
      'Morning',
      'Afternoon',
      'Evening',
    ]);
    await tester.pumpWidget(const SizedBox.shrink());
    await session.dispose();
  });

  testWidgets('tools sheet header fits 320px at 200% text scaling', (
    tester,
  ) async {
    final repository = Repository(true);
    final session = ClassroomSession(
      repository,
      pollInterval: const Duration(hours: 1),
    );
    await session.start();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 460,
              child: ClassroomToolsPanel(
                classroom: session,
                showHeader: true,
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Wrap), findsWidgets);
    expect(find.byIcon(Icons.close_rounded), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await session.dispose();
  });

  testWidgets(
    'teacher publishes tools and student answers without teacher controls',
    (tester) async {
      for (final teacher in [true, false]) {
        final repository = Repository(teacher);
        final session = ClassroomSession(
          repository,
          pollInterval: const Duration(hours: 1),
        );
        await session.start();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ClassroomToolsPanel(classroom: session)),
          ),
        );
        await tester.pump();
        if (teacher) {
          await tester.tap(find.text('Announcement'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), 'Hello class');
          await tester.tap(find.text('Publish'));
          await tester.pumpAndSettle();
          expect(repository.calls.single.$1, 'tool.notice.publish');
          expect(repository.calls.single.$2['text'], 'Hello class');
        } else {
          expect(find.text('Announcement'), findsNothing);
          await tester.tap(find.text('4'));
          await tester.pump();
          expect(repository.calls.single.$1, 'tool.activity.answer');
          expect(repository.calls.single.$2['option'], 1);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await session.dispose();
      }
    },
  );
  testWidgets('annotation toolbar fits a phone and students cannot edit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final teacher in [true, false]) {
      final repository = Repository(teacher);
      final session = ClassroomSession(
        repository,
        pollInterval: const Duration(hours: 1),
      );
      await session.start();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 180,
                child: ClassroomAnnotationOverlay(
                  session: session.annotations,
                  participantId: 'teacher1',
                  localShare: teacher,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      if (teacher) {
        await tester.tap(find.byTooltip('Annotate'));
        await tester.pump();
        expect(find.byTooltip('Pen'), findsOneWidget);
        expect(find.byTooltip('Undo'), findsOneWidget);
      } else {
        expect(find.byTooltip('Annotate'), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await session.dispose();
    }
  });
  for (final count in [2, 8]) {
    testWidgets(
      'quiz publishes $count options and the selected numbered answer',
      (tester) async {
        final repo = Repository(true);
        final session = ClassroomSession(
          repo,
          pollInterval: const Duration(hours: 1),
        );
        await session.start();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ClassroomToolsPanel(classroom: session)),
          ),
        );
        await tester.tap(find.text('Quiz'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'Question');
        final options = List.generate(count, (i) => 'Option ${i + 1}');
        await tester.enterText(
          find.byType(TextField).at(1),
          '\n${options.join('\n\n')}\n',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(DropdownButtonFormField<int>));
        await tester.pumpAndSettle();
        final answer = find.text('$count. Option $count').last;
        await tester.ensureVisible(answer);
        await tester.tap(answer);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Publish'));
        await tester.pumpAndSettle();
        expect(repo.calls.single.$2['options'], options);
        expect(repo.calls.single.$2['correctOption'], count - 1);
        expect(find.byType(RealtimeGlassDialog), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await session.dispose();
      },
    );
  }

  testWidgets(
    'quiz validation and publication failures retain the dialog and its input',
    (tester) async {
      final repo = Repository(true);
      final session = ClassroomSession(
        repo,
        pollInterval: const Duration(hours: 1),
      );
      await session.start();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ClassroomToolsPanel(classroom: session)),
        ),
      );
      await tester.tap(find.text('Quiz'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).at(0),
        'Keep this question',
      );
      await tester.enterText(find.byType(TextField).at(1), 'A\nA');
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(find.text('Options must be distinct.'), findsOneWidget);
      expect(repo.calls, isEmpty);
      await tester.enterText(find.byType(TextField).at(1), 'A\nB');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2. B').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(1), 'A\nC');
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(find.text('Select a valid correct answer.'), findsOneWidget);
      expect(repo.calls, isEmpty);
      await tester.enterText(find.byType(TextField).at(1), 'A');
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(find.text('Enter 2–8 options.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), 'A\nC');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2. C').last);
      await tester.pumpAndSettle();
      repo.fail = true;
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Publish failed'), findsOneWidget);
      expect(find.byType(RealtimeGlassDialog), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
        'Keep this question',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
        'A\nC',
      );
      repo.fail = false;
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(find.byType(RealtimeGlassDialog), findsNothing);
      expect(repo.calls.last.$2['correctOption'], 1);
      await tester.pumpWidget(const SizedBox.shrink());
      await session.dispose();
    },
  );
}
