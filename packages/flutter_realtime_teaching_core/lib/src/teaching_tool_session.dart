import 'classroom_activity_kind.dart';
import 'classroom_attendance.dart';
import 'classroom_tools_state.dart';

abstract interface class TeachingParticipant {
  String get userId;
  String get displayName;
  String? get avatarUrl;
}

/// Room-mode-independent projection; the backend remains authoritative.
abstract interface class TeachingToolSnapshot {
  ClassroomToolsState? get tools;
  bool get canPublishTeachingTools;
  List<ClassroomAttendance> get attendance;
  List<TeachingParticipant> get teachingParticipants;
}

/// The host owns lifecycle and authorization; shared widgets use this contract.
abstract interface class TeachingToolSession {
  TeachingToolSnapshot? get state;
  Stream<TeachingToolSnapshot> get states;
  Stream<Object> get errors;
  Future<void> publishAnnouncement(String text);
  Future<void> remindFocus(String text);
  Future<void> publishHomework({
    required String title,
    required String instructions,
    DateTime? dueAt,
  });
  Future<void> shareMaterial({required String title, required String url});
  Future<void> startTimer({required String title, required Duration duration});
  Future<void> stopTimer();
  Future<void> extendTimer(Duration duration);
  Future<void> publishActivity({
    required ClassroomActivityKind kind,
    required String title,
    required List<String> options,
    int? correctOption,
  });
  Future<void> answerActivity(String activityId, int option);
  Future<void> closeActivity(String activityId);
}
