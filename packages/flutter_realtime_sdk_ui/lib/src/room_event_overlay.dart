import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;

import 'package:flutter/material.dart';
import 'package:flutter_realtime_sdk_runtime/flutter_realtime_sdk_runtime.dart';
import 'package:flutter_realtime_classroom_preset/flutter_realtime_classroom_preset.dart';
import 'package:flutter_realtime_teaching_preset/flutter_realtime_teaching_preset.dart';
import 'package:flutter_realtime_classroom_ui/flutter_realtime_classroom_ui.dart';
import 'package:flutter_realtime_shared_content_preset/flutter_realtime_shared_content_preset.dart';
import 'package:flutter_realtime_room_ui/flutter_realtime_room_ui.dart'
    show RealtimeRoomUiAction;
import 'room_ui_controller.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';

/// Connects the message-center entry in a room's navigation to its single
/// event overlay. The unread count stays with the same event history.
class RealtimeRoomMessageCenterController extends ValueNotifier<int> {
  RealtimeRoomMessageCenterController() : super(0);

  Future<void> Function()? _open;

  void open() {
    final action = _open;
    if (action != null) unawaited(action());
  }
}

/// Reusable room feedback for trusted classroom, media and recording events.
///
/// Place it inside the host application's stage Stack. The SDK owns the event
/// interpretation; the host retains complete control of layout and placement.
/// Notifications are derived from authenticated classroom snapshots, not from
/// untrusted realtime transport messages. Initial snapshots never replay toasts.
class RealtimeRoomEventOverlay extends StatefulWidget {
  const RealtimeRoomEventOverlay({
    super.key,
    this.classroom,
    this.room,
    this.roomMode,
    this.showClassroom = true,
    this.showTeachingTools = true,
    this.messageCenter,
    this.toastDuration = const Duration(seconds: 5),
    this.publishTools = ClassroomToolKind.values,
  }) : assert(room != null || classroom != null);

  final ClassroomSession? classroom;
  final RealtimeRoom? room;

  /// Explicit page mode for direct rooms without backend mode metadata.
  final MediaRoomMode? roomMode;
  final bool showClassroom;
  final bool showTeachingTools;

  /// When supplied, the host places the persistent entry outside the stage.
  /// The overlay still owns transient feedback, timer and message history.
  final RealtimeRoomMessageCenterController? messageCenter;
  final Duration toastDuration;
  final List<ClassroomToolKind> publishTools;

  @override
  State<RealtimeRoomEventOverlay> createState() =>
      _RealtimeRoomEventOverlayState();
}

class _RoomToast {
  const _RoomToast(
    this.id,
    this.zh,
    this.en,
    this.until, {
    this.tab,
    this.activityId,
  });
  final String id, zh, en;
  final Duration until;
  final int? tab;
  final String? activityId;
}

class _RealtimeRoomEventOverlayState extends State<RealtimeRoomEventOverlay> {
  bool get _isLive =>
      widget.roomMode == MediaRoomMode.broadcast ||
      (widget.roomMode == null &&
          widget.room?.media.backendMetadata['roomMode'] ==
              MediaRoomMode.broadcast.wireName);
  bool get _isLesson =>
      !_isLive &&
      (widget.classroom != null ||
          (widget.showClassroom && widget.room?.classroom != null));
  String get _sceneZh => _isLive
      ? '直播'
      : _isLesson
      ? '课堂'
      : '会议';
  String get _sceneEn => _isLive
      ? 'live stream'
      : _isLesson
      ? 'classroom'
      : 'meeting';
  String get _leaderZh => _isLive
      ? '主播'
      : _isLesson
      ? '老师'
      : '主持人';
  String get _leaderEn => _isLive
      ? 'Host'
      : _isLesson
      ? 'Teacher'
      : 'Host';
  String get _messagesEn => _isLive
      ? 'Live messages'
      : _isLesson
      ? 'Classroom messages'
      : 'Meeting messages';
  StreamSubscription<ClassroomStateEvent>? _events;
  StreamSubscription<ClassroomNotification>? _notifications;
  StreamSubscription<ClassroomState>? _states;
  Timer? _clock;
  Duration _elapsed = Duration.zero;
  ClassroomSession? get _classroom {
    if (widget.classroom != null) return widget.classroom;
    final room = widget.room;
    if (room?.classroom != null) {
      return widget.showClassroom && widget.showTeachingTools
          ? room!.classroom
          : null;
    }
    return widget.showTeachingTools ? room?.teachingSession : null;
  }

  void _syncUnreadAfterBuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.messageCenter?.value = _unread;
    });
  }

  StreamSubscription<RealtimeEvent>? _roomEvents;
  StreamSubscription<RecordingStatus>? _recording;
  StreamSubscription<SharedContentStatus>? _shared;
  int _seenActionSequence = 0;
  RealtimeRoomUiController? _controller;
  SharedContentMode? _lastMode;
  RecordingStatus? _lastRecording;
  Object? _lastSharedError;
  MediaSessionState? _lastConnection;
  String? _persistentZh, _persistentEn;

  final List<_RoomToast> _visible = [];
  final _history = ValueNotifier<List<_RoomToast>>([]);
  int _unread = 0;
  bool _centerOpen = false;
  bool _timerBusy = false;
  DateTime? _expiredTimerNotified;
  ClassroomTimer? _previousTimer;

  @override
  void initState() {
    super.initState();
    widget.messageCenter?._open = _openCenter;
    _subscribe();
    _clock = Timer.periodic(const Duration(seconds: 1), (timer) {
      _elapsed = Duration(seconds: timer.tick);
      if (!mounted) return;
      final current = _classroom?.state?.tools?.timer;
      final active = current != null && current.remaining() > Duration.zero;
      if (current != null &&
          !active &&
          _expiredTimerNotified != current.endsAt) {
        _expiredTimerNotified = current.endsAt;
        _show(
          '$_sceneZh倒计时已结束',
          '${_isLesson
              ? 'Classroom'
              : _isLive
              ? 'Live'
              : 'Meeting'} timer finished',
          tab: 0,
        );
      }
      if (_visible.isEmpty && !active) return;
      setState(() => _visible.removeWhere((t) => t.until <= _elapsed));
    });
  }

  void _subscribe() {
    _previousTimer = _classroom?.state?.tools?.timer;
    _expiredTimerNotified = _previousTimer?.remaining() == Duration.zero
        ? _previousTimer?.endsAt
        : null;
    _lastMode = widget.room?.sharedContent?.content?.mode;
    _lastRecording = widget.room?.recordingStatus;
    _lastConnection = widget.room?.media.snapshot.state;
    _roomEvents = widget.room?.events.listen(_onRoomEvent);
    _recording = widget.room?.recordingStatuses.listen((status) {
      final previous = _lastRecording;
      _lastRecording = status;
      if (previous == null || previous == status) return;
      if (status == RecordingStatus.recording) {
        _show('录制已开始', 'Recording started');
      }
      if ((previous == RecordingStatus.stopping ||
              previous == RecordingStatus.recording) &&
          (status == RecordingStatus.completed ||
              status == RecordingStatus.processing ||
              status == RecordingStatus.idle)) {
        _show('录制已停止', 'Recording stopped');
      }
    });
    _shared = widget.room?.sharedContent?.statuses.listen((status) {
      final mode = status.content?.mode;
      final previous = _lastMode;
      _lastMode = mode;
      if (previous != null && mode != null && mode != previous) {
        switch (mode) {
          case SharedContentMode.members:
            _show('共享已结束', 'Sharing ended');
          case SharedContentMode.screen:
            _show('屏幕共享已开始', 'Screen sharing started');
          case SharedContentMode.whiteboard:
            _show('已打开白板', 'Whiteboard opened');
        }
      }
      final error = status.error;
      if (error != null && !identical(error, _lastSharedError)) {
        _lastSharedError = error;
        if (mounted) _controller?.reportActionError(error);
      }
    });
    _events = _classroom?.events.listen(_onEvent);
    _notifications = _classroom?.notifications.listen(_onNotification);
    _states = _classroom?.states.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant RealtimeRoomEventOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.messageCenter != widget.messageCenter) {
      oldWidget.messageCenter?._open = null;
      widget.messageCenter?._open = _openCenter;
      _syncUnreadAfterBuild();
    }
    if (oldWidget.classroom != widget.classroom ||
        oldWidget.room != widget.room ||
        oldWidget.roomMode != widget.roomMode ||
        oldWidget.showClassroom != widget.showClassroom ||
        oldWidget.showTeachingTools != widget.showTeachingTools) {
      unawaited(_events?.cancel());
      unawaited(_notifications?.cancel());
      unawaited(_states?.cancel());
      unawaited(_roomEvents?.cancel());
      unawaited(_recording?.cancel());
      unawaited(_shared?.cancel());
      _persistentZh = _persistentEn = null;
      _visible.clear();
      _history.value = [];
      _unread = 0;
      _syncUnreadAfterBuild();
      _subscribe();
    }
  }

  @override
  void dispose() {
    widget.messageCenter?._open = null;
    _clock?.cancel();
    _history.dispose();
    unawaited(_roomEvents?.cancel());
    unawaited(_recording?.cancel());
    unawaited(_shared?.cancel());
    _controller?.removeListener(_onActionCompleted);
    unawaited(_events?.cancel());
    unawaited(_notifications?.cancel());
    unawaited(_states?.cancel());
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = widget.room == null
        ? null
        : RealtimeRoomUiScope.maybeOf(context);
    if (identical(controller, _controller)) return;
    _controller?.removeListener(_onActionCompleted);
    _controller = controller;
    _seenActionSequence = controller?.lastCompletedAction?.sequence ?? 0;
    controller?.addListener(_onActionCompleted);
  }

  void _onActionCompleted() {
    final controller = _controller;
    final completed = controller?.lastCompletedAction;
    if (completed == null || completed.sequence <= _seenActionSequence) return;
    _seenActionSequence = completed.sequence;
    if (completed.action == RealtimeRoomUiAction.participantManagement) {
      if (controller!.bulkMuteFailures.isEmpty) {
        _show('成员管理操作已完成', 'Participant management completed');
      } else {
        _show(
          '部分成员操作失败，请重试',
          'Some participant actions failed. Retry the failed actions.',
        );
      }
    }
  }

  void _onRoomEvent(RealtimeEvent event) {
    if (!mounted) return;
    if (event case RealtimeStateChanged(:final state)) {
      if (_lastConnection == state.media) return;
      final previous = _lastConnection;
      _lastConnection = state.media;
      if (state.media == MediaSessionState.reconnecting) {
        setState(() {
          _persistentZh = '连接中断，正在重连…';
          _persistentEn = 'Connection lost. Reconnecting…';
        });
      } else if (state.media == MediaSessionState.connected) {
        setState(() {
          _persistentZh = _persistentEn = null;
        });
        if (previous == MediaSessionState.reconnecting) {
          _show('连接已恢复', 'Connection restored');
        }
      } else if (state.media == MediaSessionState.ended ||
          state.media == MediaSessionState.failed) {
        setState(() {
          _persistentZh = '当前会话已结束';
          _persistentEn = 'This session has ended';
        });
      }
    }
    if (event case RealtimeMediaEvent(:final event)) {
      if (event is MediaParticipantJoined && _classroom == null) {
        _show(
          '${event.participant.displayName} 加入了$_sceneZh',
          '${event.participant.displayName} joined the $_sceneEn',
        );
      }
      if (event is MediaParticipantLeft && _classroom == null) {
        _show(
          '${event.displayName ?? event.participantId} 离开了$_sceneZh',
          '${event.displayName ?? event.participantId} left the $_sceneEn',
        );
      }
      if (widget.room?.sharedContent == null &&
          event is MediaTrackPublished &&
          event.track.isScreenShare) {
        _show('屏幕共享已开始', 'Screen sharing started');
      }
      if (widget.room?.sharedContent == null &&
          event is MediaTrackUnpublished &&
          event.wasScreenShare) {
        _show('屏幕共享已结束', 'Screen sharing ended');
      }
    }
  }

  void _show(
    String zh,
    String en, {
    String? dedupeKey,
    int? tab,
    String? activityId,
  }) {
    final id = dedupeKey ?? '$zh|$en';
    if (!mounted) return;
    if (_visible.any((toast) => toast.id == id && toast.until > _elapsed)) {
      return;
    }
    final toast = _RoomToast(
      id,
      zh,
      en,
      _elapsed +
          widget.toastDuration +
          (tab == null ? Duration.zero : const Duration(seconds: 5)),
      tab: tab,
      activityId: activityId,
    );
    if (_classroom != null) {
      final entries = [..._history.value, toast];
      _history.value = List.unmodifiable(
        entries.skip(entries.length > 100 ? entries.length - 100 : 0),
      );
    }
    if (tab != null && !_centerOpen) {
      _unread++;
      widget.messageCenter?.value = _unread;
    }
    setState(() {
      if (_visible.length >= 3) {
        final ordinary = _visible.indexWhere((item) => item.tab == null);
        if (ordinary >= 0) {
          _visible.removeAt(ordinary);
        } else if (tab == null) {
          return;
        } else {
          _visible.removeAt(0);
        }
      }
      _visible.add(toast);
    });
  }

  Future<void> _runTimer(Future<void> Function() action) async {
    if (_timerBusy || _classroom?.state?.isTeacher != true) return;
    setState(() => _timerBusy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        if (_controller != null) {
          _controller!.reportActionError(error);
        } else {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(SnackBar(content: Text(error.toString())));
        }
      }
    } finally {
      if (mounted) setState(() => _timerBusy = false);
    }
  }

  Future<void> _openCenter({int tab = 0, String? activityId}) async {
    final classroom = _classroom;
    if (classroom == null || _centerOpen) return;
    setState(() {
      _centerOpen = true;
      _unread = 0;
    });
    widget.messageCenter?.value = 0;
    try {
      await showDialog<void>(
        context: context,
        builder: (dialog) => _ClassroomEventCenter(
          classroom: classroom,
          sceneZh: _sceneZh,
          messagesEn: _messagesEn,
          history: _history,
          initialTab: tab,
          activityId: activityId,
          publishTools: widget.publishTools,
        ),
      );
    } finally {
      if (mounted) setState(() => _centerOpen = false);
    }
  }

  void _onEvent(ClassroomStateEvent event) {
    final state = _classroom?.state;
    if (state == null) return;
    final person = state.students
        .where((s) => s.userId == event.userId)
        .firstOrNull;
    final question = state.questions
        .where((q) => q.id == event.questionId)
        .firstOrNull;
    final isSelf = event.userId == state.selfUserId;
    final name = person?.displayName.isNotEmpty == true
        ? person!.displayName
        : question?.displayName.isNotEmpty == true
        ? question!.displayName
        : event.userId;
    final selfPermissionChange =
        !state.isTeacher &&
        event.userId == state.selfUserId &&
        (event.kind == ClassroomStateEventKind.speakGranted ||
            event.kind == ClassroomStateEventKind.speakRevoked);
    final (zh, en) = switch (event.kind) {
      ClassroomStateEventKind.handRaised => ('举手了', 'raised a hand'),
      ClassroomStateEventKind.handLowered => ('取消了举手', 'lowered a hand'),
      ClassroomStateEventKind.speakGranted =>
        selfPermissionChange
            ? (
                '$_leaderZh已允许你发言，请打开麦克风',
                '$_leaderEn allowed you to speak. Turn on your microphone.',
              )
            : ('获得发言权限', 'was allowed to speak'),
      ClassroomStateEventKind.speakRevoked =>
        selfPermissionChange
            ? ('$_leaderZh已收回你的发言权限', 'Your speaking permission was revoked.')
            : ('发言权限已撤销', 'lost speaking permission'),
      ClassroomStateEventKind.questionAsked => ('提出了问题', 'asked a question'),
      ClassroomStateEventKind.questionAnswered => (
        '问题获得回答',
        'received an answer',
      ),
      ClassroomStateEventKind.questionResolved => (
        '问题已解决',
        'had a question resolved',
      ),
      ClassroomStateEventKind.studentJoined => (
        '加入了$_sceneZh',
        'joined the $_sceneEn',
      ),
      ClassroomStateEventKind.studentLeft => (
        '离开了$_sceneZh',
        'left the $_sceneEn',
      ),
      ClassroomStateEventKind.feedbackSent => (
        '发送了$_sceneZh反馈',
        'sent $_sceneEn feedback',
      ),
    };
    _show(
      selfPermissionChange ? zh : '${isSelf ? '你' : name} $zh',
      selfPermissionChange ? en : '${isSelf ? 'You' : name} $en',
      dedupeKey:
          'classroom:${event.kind}:${event.revision}:${event.userId}:${event.questionId}:${event.feedbackId}',
    );
  }

  void _onNotification(ClassroomNotification notice) {
    final tools = _classroom?.state?.tools;
    // Hand, speaking and Q&A already arrive via events; do not double-toast.
    switch (notice.kind) {
      case ClassroomNotificationKind.noticePublished:
        final latest = notice.itemId == null
            ? tools?.notices.lastOrNull
            : tools?.notices.where((n) => n.id == notice.itemId).firstOrNull;
        if (latest != null) {
          _show(
            '$_sceneZh通知：${latest.text}',
            'Announcement: ${latest.text}',
            tab: 0,
            dedupeKey: 'notice:${latest.id}',
          );
        }
      case ClassroomNotificationKind.homeworkPublished:
        final latest = notice.itemId == null
            ? tools?.homework.lastOrNull
            : tools?.homework.where((h) => h.id == notice.itemId).firstOrNull;
        if (latest != null) {
          _show(
            '$_leaderZh发布了作业：${latest.title}',
            'Homework published: ${latest.title}',
            tab: 0,
            dedupeKey: 'homework:${latest.id}',
          );
        }
      case ClassroomNotificationKind.materialShared:
        final latest = notice.itemId == null
            ? tools?.materials.lastOrNull
            : tools?.materials.where((m) => m.id == notice.itemId).firstOrNull;
        if (latest != null) {
          _show(
            '$_leaderZh分享了资料：${latest.title}',
            'Material shared: ${latest.title}',
            tab: 0,
            dedupeKey: 'material:${latest.id}',
          );
        }
      case ClassroomNotificationKind.activityPublished:
        final latest = notice.itemId == null
            ? tools?.activities.lastOrNull
            : tools?.activities.where((a) => a.id == notice.itemId).firstOrNull;
        if (latest != null) {
          _show(
            '$_leaderZh发布了互动：${latest.title}',
            'Activity published: ${latest.title}',
            tab: 0,
            activityId: latest.id,
            dedupeKey: 'activity:${latest.id}',
          );
        }
      case ClassroomNotificationKind.activityUpdated:
        final item = tools?.activities
            .where((a) => a.id == notice.itemId)
            .firstOrNull;
        if (item != null) {
          _show(
            _classroom?.state?.isTeacher == true
                ? '${item.title}：有${_isLesson
                      ? '学生'
                      : _isLive
                      ? '观众'
                      : '成员'}提交了回答（共 ${item.responseCount} 人）'
                : '你已提交互动回答：${item.title}',
            _classroom?.state?.isTeacher == true
                ? 'New response to ${item.title} (${item.responseCount} participants)'
                : 'Your answer was submitted: ${item.title}',
          );
        }
      case ClassroomNotificationKind.activityClosed:
        final item = tools?.activities
            .where((a) => a.id == notice.itemId)
            .firstOrNull;
        if (item != null) {
          _show(
            '互动已结束：${item.title}',
            'Activity closed: ${item.title}',
            tab: 0,
            activityId: item.id,
          );
        }
      case ClassroomNotificationKind.timerChanged:
        final timer = tools?.timer;
        final previous = _previousTimer;
        _previousTimer = timer;
        _expiredTimerNotified = timer?.remaining() == Duration.zero
            ? timer?.endsAt
            : null;
        _show(
          timer == null
              ? '$_sceneZh倒计时已停止'
              : previous == null
              ? '$_sceneZh倒计时已开始：${timer.title}'
              : '$_sceneZh倒计时已更新：${timer.title}',
          timer == null
              ? '${_isLesson
                    ? 'Classroom'
                    : _isLive
                    ? 'Live'
                    : 'Meeting'} timer stopped'
              : previous == null
              ? 'Timer started: ${timer.title}'
              : 'Timer updated: ${timer.title}',
          tab: 0,
          dedupeKey: 'timer:${notice.revision}',
        );
      case ClassroomNotificationKind.notePublished:
      case ClassroomNotificationKind.noteUpdated:
        final note = _classroom?.state?.notes
            ?.where((n) => n.id == notice.itemId && n.isPublic)
            .firstOrNull;
        if (note != null) {
          final labelZh = note.isMinutes
              ? '$_sceneZh纪要'
              : note.kind == ClassroomNoteKind.chapter
              ? '$_sceneZh章节'
              : '$_sceneZh笔记';
          final labelEn = note.isMinutes
              ? (_isLesson
                    ? 'Lesson minutes'
                    : _isLive
                    ? 'Live minutes'
                    : 'Meeting minutes')
              : note.kind == ClassroomNoteKind.chapter
              ? (_isLesson ? 'Lesson chapter' : 'Chapter')
              : (_isLesson ? 'Lesson note' : 'Note');
          final updated = notice.kind == ClassroomNotificationKind.noteUpdated;
          _show(
            updated ? '$labelZh 已更新' : '$_leaderZh发布了$labelZh',
            updated ? '$labelEn updated' : '$labelEn published',
            tab: 1,
            dedupeKey: 'note:${notice.itemId}:${notice.revision}',
          );
        }
      case ClassroomNotificationKind.noteRemoved:
        _show(
          '公开$_sceneZh记录已撤回',
          'A shared $_sceneEn record was withdrawn',
          tab: 1,
          dedupeKey: 'note-removed:${notice.itemId}:${notice.revision}',
        );
      case ClassroomNotificationKind.handRaised:
      case ClassroomNotificationKind.speakGranted:
      case ClassroomNotificationKind.questionAsked:
      case ClassroomNotificationKind.questionAnswered:
      case ClassroomNotificationKind.feedbackReceived:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = RealtimeStrings.of(context).isZh;
    final classroom = _classroom;
    final current = classroom?.state?.tools?.timer;
    final timer = current != null && current.remaining() > Duration.zero
        ? current
        : null;
    if (classroom == null && _visible.isEmpty && _persistentZh == null) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      ignoring: classroom == null,
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 440,
              maxHeight: constraints.hasBoundedHeight
                  ? constraints.maxHeight
                  : MediaQuery.sizeOf(context).height * .4,
            ),
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              hitTestBehavior: HitTestBehavior.deferToChild,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (classroom != null && widget.messageCenter == null)
                    ActionChip(
                      key: const ValueKey('classroom-event-center'),
                      avatar: const Icon(
                        Icons.notifications_outlined,
                        size: 17,
                      ),
                      label: Text(
                        (zh ? '$_sceneZh消息' : _messagesEn) +
                            (_unread > 0 ? ' ($_unread)' : ''),
                      ),
                      onPressed: () => unawaited(_openCenter()),
                    ),
                  if (_persistentZh != null)
                    IgnorePointer(
                      child: Semantics(
                        liveRegion: true,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(zh ? _persistentZh! : _persistentEn!),
                          ),
                        ),
                      ),
                    ),
                  if (timer != null)
                    Card(
                      key: const Key('classroom-shared-timer'),
                      color: Theme.of(context).colorScheme.surface,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.timer_outlined, size: 19),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    timer.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  _formatRemaining(timer.remaining()),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (classroom?.state?.isTeacher == true)
                              Wrap(
                                spacing: 8,
                                alignment: WrapAlignment.end,
                                children: [
                                  TextButton.icon(
                                    key: const ValueKey(
                                      'classroom-overlay-extend-timer',
                                    ),
                                    onPressed: _timerBusy
                                        ? null
                                        : () => unawaited(
                                            _runTimer(
                                              () => classroom!.extendTimer(
                                                const Duration(minutes: 1),
                                              ),
                                            ),
                                          ),
                                    icon: const Icon(Icons.more_time, size: 17),
                                    label: Text(zh ? '+1 分钟' : '+1 minute'),
                                  ),
                                  TextButton.icon(
                                    key: const ValueKey(
                                      'classroom-overlay-stop-timer',
                                    ),
                                    onPressed: _timerBusy
                                        ? null
                                        : () => unawaited(
                                            _runTimer(classroom!.stopTimer),
                                          ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                                    icon: const Icon(
                                      Icons.stop_circle_outlined,
                                      size: 17,
                                    ),
                                    label: Text(zh ? '停止计时' : 'Stop timer'),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  for (final toast in _visible)
                    IgnorePointer(
                      ignoring: toast.tab == null,
                      child: Card(
                        key: ObjectKey(toast),
                        color: Theme.of(context).colorScheme.inverseSurface,
                        child: InkWell(
                          onTap: toast.tab == null
                              ? null
                              : () => unawaited(
                                  _openCenter(
                                    tab: toast.tab!,
                                    activityId: toast.activityId,
                                  ),
                                ),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Semantics(
                              liveRegion: true,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      zh ? toast.zh : toast.en,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onInverseSurface,
                                      ),
                                    ),
                                  ),
                                  if (toast.tab != null)
                                    Icon(
                                      Icons.chevron_right,
                                      size: 17,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onInverseSurface,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatRemaining(Duration remaining) {
    final seconds = (remaining.inMilliseconds + 999) ~/ 1000;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}

/// Authoritative tools remain accessible after the transient overlay expires,
/// including for late joiners. Recent informational events are session-local.
class _ClassroomEventCenter extends StatelessWidget {
  const _ClassroomEventCenter({
    required this.classroom,
    required this.sceneZh,
    required this.messagesEn,
    required this.history,
    required this.initialTab,
    this.activityId,
    required this.publishTools,
  });
  final ClassroomSession classroom;
  final String sceneZh, messagesEn;
  final ValueListenable<List<_RoomToast>> history;
  final int initialTab;
  final String? activityId;
  final List<ClassroomToolKind> publishTools;

  @override
  Widget build(BuildContext context) {
    final zh = RealtimeStrings.of(context).isZh;
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 600 || size.height < 480;
    final content = SizedBox(
      width: compact ? double.infinity : 600,
      height: compact ? double.infinity : size.height * .80,
      child: DefaultTabController(
        length: 3,
        initialIndex: initialTab,
        child: Column(
          children: [
            ListTile(
              title: Text(zh ? '$sceneZh消息中心' : messagesEn),
              trailing: IconButton(
                tooltip: zh ? '关闭' : 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            TabBar(
              isScrollable:
                  compact || MediaQuery.textScalerOf(context).scale(14) > 18,
              tabAlignment:
                  compact || MediaQuery.textScalerOf(context).scale(14) > 18
                  ? TabAlignment.start
                  : TabAlignment.fill,
              tabs: [
                Tab(text: zh ? '$sceneZh工具' : 'Tools'),
                Tab(text: zh ? '公开记录' : 'Shared notes'),
                Tab(text: zh ? '近期事件' : 'Recent events'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  ClassroomToolsPanel(
                    classroom: classroom,
                    focusedActivityId: activityId,
                    publishTools: publishTools,
                  ),
                  StreamBuilder<ClassroomState>(
                    stream: classroom.states,
                    initialData: classroom.state,
                    builder: (context, snapshot) {
                      final notes = (snapshot.data?.notes ?? <ClassroomNote>[])
                          .where((note) => note.isPublic)
                          .toList()
                          .reversed
                          .toList();
                      if (notes.isEmpty) {
                        return Center(
                          child: Text(zh ? '暂无公开记录' : 'No shared notes yet'),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: notes.length,
                        itemBuilder: (context, i) {
                          final note = notes[i];
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    note.isMinutes
                                        ? (zh
                                              ? '$sceneZh纪要'
                                              : sceneZh == '课堂'
                                              ? 'Lesson minutes'
                                              : sceneZh == '直播'
                                              ? 'Live minutes'
                                              : 'Meeting minutes')
                                        : note.kind == ClassroomNoteKind.chapter
                                        ? (zh ? '章节' : 'Chapter')
                                        : (zh ? '笔记' : 'Note'),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 8),
                                  SelectableText(note.text),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                  ValueListenableBuilder<List<_RoomToast>>(
                    valueListenable: history,
                    builder: (context, entries, _) {
                      if (entries.isEmpty) {
                        return Center(
                          child: Text(zh ? '暂无近期事件' : 'No recent events'),
                        );
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final item = entries[entries.length - 1 - i];
                          return ListTile(
                            title: Text(zh ? item.zh : item.en),
                            trailing: item.tab == null
                                ? null
                                : const Icon(Icons.chevron_right),
                            onTap: item.tab == null
                                ? null
                                : () => DefaultTabController.of(
                                    context,
                                  ).animateTo(item.tab!),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (compact) {
      return Dialog.fullscreen(child: SafeArea(child: content));
    }
    return Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: content,
    );
  }
}
