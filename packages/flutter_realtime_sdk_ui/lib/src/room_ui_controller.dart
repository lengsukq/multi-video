import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_realtime_room_ui/flutter_realtime_room_ui.dart'
    as room_ui;
import 'package:flutter_realtime_room_ui/flutter_realtime_room_ui.dart'
    show RealtimeRoomUiAction;
import 'package:flutter_realtime_live_preset/flutter_realtime_live_preset.dart';
import 'package:flutter_realtime_classroom_preset/flutter_realtime_classroom_preset.dart';
import 'package:flutter_realtime_teaching_preset/flutter_realtime_teaching_preset.dart';
import 'package:flutter_realtime_sdk_runtime/flutter_realtime_sdk_runtime.dart'
    show Cleanup, MediaRole, MediaSessionState, RealtimeRoomControls;

class RealtimeRoomUiController extends room_ui.RealtimeRoomUiController {
  final Set<String> _pendingTools = {};

  bool isToolPending(String id) => _pendingTools.contains(id);

  /// UI extension actions share this controller's room lifetime and errors.
  /// Duplicate taps while the same action is pending are ignored.
  Future<void> executeTool(String id, FutureOr<void> Function() action) async {
    if (isDisposed || !_pendingTools.add(id)) return;
    notifyListeners();
    try {
      await action();
    } catch (error) {
      if (!isDisposed) reportActionError(error);
    } finally {
      _pendingTools.remove(id);
      if (!isDisposed) notifyListeners();
    }
  }

  RealtimeRoomUiController(
    super.room, {
    super.initialCameraPosition,
    super.onActionError,
  }) {
    _classroomSubscription = room.teachingTools?.states
        .map<Object?>((_) => null)
        .listen((_) {
          if (!isDisposed) notifyListeners();
        });
    _classroomErrors = room.teachingTools?.errors.listen(reportActionError);
    _liveErrors = room.liveInteractions?.errors.listen(reportActionError);
    _liveState = room.liveInteractions?.state;
    _liveSubscription = room.liveInteractions?.states.listen((state) {
      if (isDisposed) return;
      _liveState = state;
      _syncCohostMediaRole(state);
      notifyListeners();
    });
    if (_liveState != null) {
      _syncCohostMediaRole(_liveState!);
    }
    _likeSubscription = room.liveInteractions?.likes.listen((event) {
      if (isDisposed) return;
      _receivedLikeCount += event.quantity;
      notifyListeners();
    });
  }

  void retryCohostMediaRole() {
    final latest = _liveState;
    if (latest == null || _syncingCohostRole || isDisposed) return;
    _failedCohostRole = null;
    _syncCohostMediaRole(latest);
    notifyListeners();
  }

  Future<void> publishClassroomActivity({
    required ClassroomActivityKind kind,
    required String title,
    required List<String> options,
    int? correctOption,
  }) async {
    final classroom = room.classroom;
    if (classroom == null ||
        classroomState?.capabilities.canPublishTools != true) {
      return;
    }
    await execute(
      RealtimeRoomUiAction.classroom,
      () => classroom.publishActivity(
        kind: kind,
        title: title,
        options: options,
        correctOption: correctOption,
      ),
    );
  }

  StreamSubscription<Object?>? _classroomSubscription;
  StreamSubscription<Object>? _classroomErrors, _liveErrors;
  StreamSubscription<LiveInteractionState>? _liveSubscription;
  StreamSubscription<LiveLikeEvent>? _likeSubscription;
  LiveInteractionState? _liveState;
  int _receivedLikeCount = 0;
  bool _syncingCohostRole = false;
  MediaRole? _failedCohostRole;
  LiveInteractionState? get liveState => _liveState;
  List<LiveCohostRequest> get pendingCohostRequests =>
      (_liveState?.cohostRequests ?? const <LiveCohostRequest>[])
          .where((request) => request.status == LiveCohostStatus.requested)
          .toList(growable: false);
  bool get syncingCohostRole => _syncingCohostRole;
  bool get cohostRoleSwitchFailed => _failedCohostRole != null;
  int get receivedLikeCount => _receivedLikeCount;
  bool get canRequestCohost =>
      _liveState?.cohostSupported == true &&
      (room.canSwitchMediaRole ||
          selfCohostStatus == LiveCohostStatus.requested ||
          selfCohostStatus == LiveCohostStatus.active ||
          selfCohostStatus == LiveCohostStatus.approved) &&
      room.media.role != MediaRole.host &&
      _liveState?.selfUserId != _liveState?.recipientId;
  LiveCohostStatus get selfCohostStatus =>
      _liveState?.selfCohostStatus ?? LiveCohostStatus.none;

  void _syncCohostMediaRole(LiveInteractionState state) {
    if (_syncingCohostRole || isDisposed || !room.canSwitchMediaRole) return;
    if (room.media.role == MediaRole.host) return;
    final target =
        (state.selfCohostStatus == LiveCohostStatus.approved ||
            state.selfCohostStatus == LiveCohostStatus.active)
        ? MediaRole.participant
        : MediaRole.viewer;
    if (room.media.role == target &&
        room.snapshot.state == MediaSessionState.connected) {
      _failedCohostRole = null;
      return;
    }
    if (_failedCohostRole == target) return;
    _failedCohostRole = null;
    _syncingCohostRole = true;
    unawaited(_applyCohostMediaRole(target));
  }

  Future<void> _applyCohostMediaRole(MediaRole target) async {
    try {
      await room.switchMediaRole(target);
      if (!isDisposed) {
        notifyListeners();
      }
    } catch (error) {
      _failedCohostRole = target;
      reportActionError(error);
    } finally {
      _syncingCohostRole = false;
      final latest = _liveState;
      if (!isDisposed && latest != null) {
        _syncCohostMediaRole(latest);
        notifyListeners();
      }
    }
  }

  @override
  bool get canUseMicrophone => super.canUseMicrophone && _canSpeak;
  bool get _canSpeak {
    final classroom = room.classroom;
    if (classroom == null || !snapshot.localMuted) return true;
    final state = classroom.state;
    if (state?.isTeacher == true || room.hasOwnerCredential) {
      return true;
    }
    if (state == null) return false;
    return state.students.any(
      (student) => student.userId == state.selfUserId && student.canSpeak,
    );
  }

  Future<void> answerClassroomActivity(String activityId, int option) async {
    final classroom = room.classroom;
    if (classroom == null || classroomState?.capabilities.canUseTools != true) {
      return;
    }
    await execute(
      RealtimeRoomUiAction.classroom,
      () => classroom.answerActivity(activityId, option),
    );
  }

  Future<void> closeClassroomActivity(String activityId) async {
    final classroom = room.classroom;
    if (classroom == null ||
        classroomState?.capabilities.canPublishTools != true) {
      return;
    }
    await execute(
      RealtimeRoomUiAction.classroom,
      () => classroom.closeActivity(activityId),
    );
  }

  ClassroomState? get classroomState => room.classroom?.state;
  ClassroomState? get teachingState => room.teachingSession?.state;

  /// Outstanding responses, not unread notifications. Acknowledging the
  /// workspace does not clear them; only a confirmed answer or closure does.
  int get pendingTeachingActionCount {
    final state = room.teachingTools?.state;
    if (state == null || state.canPublishTeachingTools) return 0;
    return state.tools?.activities
            .where(
              (activity) =>
                  !activity.closed &&
                  activity.selfAnswer == null &&
                  activity.options.isNotEmpty,
            )
            .length ??
        0;
  }

  bool get canRaiseHand => classroomState?.capabilities.canRaiseHand == true;
  bool get canManageQuestions =>
      teachingState?.capabilities.canManageQuestions == true;
  bool get canAskQuestion => teachingState?.capabilities.canAskQuestion == true;
  bool get canGrantSpeak => classroomState?.capabilities.canGrantSpeak == true;
  bool get canViewClassroomRoster =>
      classroomState?.capabilities.canViewRoster == true;
  bool get canManageClassroomNotes =>
      teachingState?.isTeacher == true && teachingState?.notes != null;

  Future<void> addClassroomNote(
    String text, {
    bool chapter = false,
    bool isPublic = false,
  }) async {
    if (!canManageClassroomNotes) return;
    await execute(
      RealtimeRoomUiAction.classroom,
      () => room.teachingSession!.addNote(
        text,
        chapter: chapter,
        isPublic: isPublic,
      ),
    );
  }

  Future<void> publishClassroomMinutes(String text) async {
    if (!canManageClassroomNotes) return;
    await execute(
      RealtimeRoomUiAction.classroom,
      () => room.teachingSession!.publishMinutes(text),
    );
  }

  Future<void> updateClassroomNote(
    String id,
    String text, {
    bool? isPublic,
  }) async {
    if (!canManageClassroomNotes) return;
    await execute(
      RealtimeRoomUiAction.classroom,
      () => room.teachingSession!.updateNote(id, text, isPublic: isPublic),
    );
  }

  Future<void> deleteClassroomNote(String id) async {
    if (!canManageClassroomNotes) return;
    await execute(
      RealtimeRoomUiAction.classroom,
      () => room.teachingSession!.deleteNote(id),
    );
  }

  Future<void> setHandRaised(bool raised) async {
    final classroom = room.classroom;
    if (classroom == null || !canRaiseHand) return;
    await execute(
      RealtimeRoomUiAction.classroom,
      () => raised ? classroom.raiseHand() : classroom.lowerHand(),
    );
  }

  Future<void> setStudentCanSpeak(
    String userId, {
    required bool canSpeak,
  }) async {
    final classroom = room.classroom;
    if (classroom == null || !canGrantSpeak) return;
    await execute(
      RealtimeRoomUiAction.classroom,
      () => canSpeak
          ? classroom.grantSpeak(userId)
          : classroom.revokeSpeak(userId),
    );
  }

  Future<void> askClassroomQuestion(String question) async {
    final classroom = room.teachingSession;
    if (classroom == null || !canAskQuestion || question.trim().isEmpty) return;
    await execute(
      RealtimeRoomUiAction.classroom,
      () => classroom.askQuestion(question.trim()),
    );
  }

  Future<void> answerClassroomQuestion(String id, String answer) async {
    final classroom = room.teachingSession;
    if (classroom == null || !canManageQuestions || answer.trim().isEmpty) {
      return;
    }
    await execute(
      RealtimeRoomUiAction.classroom,
      () => classroom.answerQuestion(id, answer.trim()),
    );
  }

  Future<void> resolveClassroomQuestion(String id) async {
    final classroom = room.teachingSession;
    if (classroom == null || !canManageQuestions) return;
    await execute(
      RealtimeRoomUiAction.classroom,
      () => classroom.resolveQuestion(id),
    );
  }

  Future<void> sendClassroomFeedback(ClassroomFeedbackKind kind) async {
    final classroom = room.classroom;
    if (classroom == null ||
        classroomState?.capabilities.canSendFeedback != true) {
      return;
    }
    await execute(
      RealtimeRoomUiAction.classroom,
      () => classroom.sendFeedback(kind),
    );
  }

  Future<void> sendLiveLike() async {
    final live = room.liveInteractions;
    if (live == null) return;
    await execute(RealtimeRoomUiAction.liveLike, live.sendLike);
  }

  Future<void> requestCohost() async {
    final live = room.liveInteractions;
    if (live == null || !canRequestCohost) return;
    await execute(RealtimeRoomUiAction.liveCohost, live.requestCohost);
  }

  Future<void> cancelCohost() async {
    final live = room.liveInteractions;
    if (live == null || !canRequestCohost) return;
    await execute(RealtimeRoomUiAction.liveCohost, live.cancelCohost);
  }

  Future<void> respondCohost(String userId, String action) async {
    final live = room.liveInteractions;
    if (live == null || room.media.role != MediaRole.host) return;
    await execute(
      RealtimeRoomUiAction.liveCohost,
      () => live.respondCohost(userId, action),
    );
  }

  @override
  Future<void> releaseResources() async {
    // Local subscription cancellation has no external I/O or acquisition.
    final cleanup = Cleanup(timeout: null);
    final classroomRelease = cleanup.run('room.ui.classroom', () async {
      await _classroomSubscription?.cancel();
      await _classroomErrors?.cancel();
      await _liveErrors?.cancel();
    });
    final liveRelease = cleanup.run('room.ui.live', () async {
      await _liveSubscription?.cancel();
    });
    final likeRelease = cleanup.run('room.ui.likes', () async {
      await _likeSubscription?.cancel();
    });
    final baseRelease = cleanup.run('room.ui.base', super.releaseResources);
    await Future.wait([
      classroomRelease,
      liveRelease,
      likeRelease,
      baseRelease,
    ]);
    cleanup.finish(domain: 'room.ui');
  }
}

/// Full-UI scope adds only the explicitly selected business presentation.
class RealtimeRoomUiScope extends room_ui.RealtimeRoomUiScope {
  RealtimeRoomUiScope({
    super.key,
    required super.room,
    required super.child,
    RealtimeRoomUiController? controller,
    super.onActionError,
  }) : super(
         controller: controller,
         controllerFactory: (room) =>
             RealtimeRoomUiController(room, onActionError: onActionError),
       );
  static RealtimeRoomUiController of(BuildContext context) =>
      room_ui.RealtimeRoomUiScope.of(context) as RealtimeRoomUiController;
  static RealtimeRoomUiController? maybeOf(BuildContext context) =>
      room_ui.RealtimeRoomUiScope.maybeOf(context) as RealtimeRoomUiController?;
}
