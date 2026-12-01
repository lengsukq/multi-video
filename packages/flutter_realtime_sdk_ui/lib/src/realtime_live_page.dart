import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_realtime_sdk_runtime/flutter_realtime_sdk_runtime.dart';
import '../flutter_realtime_sdk_ui.dart';
import 'meeting_shared_content.dart';
import 'realtime_live_cohost_notice.dart';
import 'prepare_room_page.dart';

/// Responsive broadcast page shared by the Demo and SDK integrations.
class RealtimeLivePage extends StatefulWidget {
  const RealtimeLivePage({
    super.key,
    required this.room,
    this.initialSettings,
    this.imagePresets = const [],
    this.loadImagePresets,
    this.onLeft,
    this.confirmBeforeLeave = true,
    this.preventScreenCapture,
    this.header,
    this.showChat = true,
    this.showLiveInteractions = true,
    this.showTeachingTools = true,
    this.showProvider = false,
    this.tools = const RealtimeRoomTools(),
  });

  final RealtimeRoom room;
  final MediaLocalPreviewSettings? initialSettings;
  final List<MediaBackgroundImagePreset> imagePresets;
  final Future<List<MediaBackgroundImagePreset>> Function()? loadImagePresets;
  final VoidCallback? onLeft;
  final bool confirmBeforeLeave;

  /// Optional UI-level override; defaults to `room.preventScreenCapture`.
  final bool? preventScreenCapture;
  final Widget? header;
  final bool showChat;
  final bool showLiveInteractions;
  final bool showTeachingTools;
  final bool showProvider;
  final RealtimeRoomTools tools;

  @override
  State<RealtimeLivePage> createState() => _RealtimeLivePageState();
}

enum _LiveSidePanel { none, chat, members }

class _RealtimeLivePageState extends State<RealtimeLivePage> {
  late Future<void> _preparing;
  StreamSubscription<RealtimeEvent>? _roomEndSubscription;
  StreamSubscription<MediaSnapshot>? _roomSnapshotEndSubscription;
  bool _remoteEndHandled = false;
  int _preparationRevision = 0;
  late Future<List<MediaBackgroundImagePreset>> _presets;
  final WhiteboardToolsController _whiteboardTools =
      WhiteboardToolsController();
  Stream<void>? _sharedContentUpdates;
  _LiveSidePanel _sidePanel = _LiveSidePanel.none;
  bool _cleanScreen = false;
  BoxFit _liveVideoFitOverride = BoxFit.contain;
  int _modalOcclusionCount = 0;
  final _messageCenter = RealtimeRoomMessageCenterController();
  late DateTime _enteredAt;

  @override
  void initState() {
    super.initState();
    _watchRoomEnd();
    _enteredAt = DateTime.now();
    _preparing = _prepare();
    _presets =
        widget.loadImagePresets?.call() ?? Future.value(widget.imagePresets);
  }

  void _onLeft() {
    if (widget.onLeft != null) {
      widget.onLeft!();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  void _watchRoomEnd() {
    final room = widget.room;
    _remoteEndHandled = false;
    var lastMediaState = room.snapshot.state;
    void finishRemoteEnd() {
      if (!mounted || _remoteEndHandled) return;
      _remoteEndHandled = true;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            RealtimeStrings.of(context).isZh
                ? '主播已结束直播'
                : 'The host ended the livestream.',
          ),
        ),
      );
      if (widget.onLeft != null) {
        widget.onLeft!();
      } else {
        if (Navigator.canPop(context)) Navigator.pop(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(room.dispose());
        });
      }
    }

    void observeMediaState(MediaSessionState current) {
      final previous = lastMediaState;
      lastMediaState = current;
      if (current == MediaSessionState.ended &&
          previous != MediaSessionState.leaving &&
          previous != MediaSessionState.ended &&
          !room.isLeaving) {
        finishRemoteEnd();
      }
    }

    _roomEndSubscription = room.events.listen((event) {
      if (event is RealtimeStateChanged) {
        observeMediaState(event.state.media);
      } else if (event is RealtimeBackendFailure &&
          event.error.code == RealtimeErrorCode.roomNotFound &&
          event.error.operation == 'room.presence.heartbeat' &&
          !room.isLeaving) {
        finishRemoteEnd();
      }
    });
    _roomSnapshotEndSubscription = room.snapshots.listen(
      (snapshot) => observeMediaState(snapshot.state),
    );
  }

  @override
  void dispose() {
    unawaited(_roomEndSubscription?.cancel());
    unawaited(_roomSnapshotEndSubscription?.cancel());
    _whiteboardTools.dispose();
    _messageCenter.dispose();
    super.dispose();
  }

  void _showActionError(RealtimeException error) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(RealtimeStrings.of(context).displayRealtimeError(error)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant RealtimeLivePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.room, widget.room)) {
      unawaited(_roomEndSubscription?.cancel());
      unawaited(_roomSnapshotEndSubscription?.cancel());
      _watchRoomEnd();
    }
    if (!identical(oldWidget.room, widget.room) ||
        oldWidget.initialSettings != widget.initialSettings) {
      _enteredAt = DateTime.now();
      _preparing = _prepare();
      _presets =
          widget.loadImagePresets?.call() ?? Future.value(widget.imagePresets);
      _sharedContentUpdates = null;
      _sidePanel = _LiveSidePanel.none;
    }
  }

  Future<void> _prepare() async {
    final revision = ++_preparationRevision;
    final room = widget.room;
    final settings = widget.initialSettings;
    bool isCurrent() =>
        mounted &&
        revision == _preparationRevision &&
        identical(widget.room, room) &&
        identical(widget.initialSettings, settings);
    await prepareRoomPageWithDeadline(
      room,
      settings,
      isCurrent: isCurrent,
      startSharedContent: room.sharedContent != null,
    );
    if (!mounted || !isCurrent()) return;
    _sharedContentUpdates = room.sharedContent?.stageUpdates;
  }

  Future<T> _withModalOcclusion<T>(Future<T> Function() action) async {
    if (mounted) setState(() => _modalOcclusionCount += 1);
    try {
      return await action();
    } finally {
      if (mounted) {
        setState(() {
          if (_modalOcclusionCount > 0) _modalOcclusionCount -= 1;
        });
      }
    }
  }

  Future<bool> _confirmLeave(BuildContext context) async {
    if (!widget.confirmBeforeLeave) return true;
    final strings = RealtimeStrings.of(context);
    final host = widget.room.media.isLogicalOwner;
    final recordingMayBeActive = {
      RecordingStatus.starting,
      RecordingStatus.recording,
      RecordingStatus.stopping,
      RecordingStatus.unknown,
    }.contains(widget.room.recordingStatus);
    return await _withModalOcclusion<bool?>(
          () => showDialog<bool>(
            context: context,
            builder: (dialogContext) => RealtimeGlassDialog(
              title: Text(host ? strings.endLive : strings.leaveRoomTitle),
              content: Text(
                host
                    ? recordingMayBeActive
                          ? '${strings.endLiveConfirmation}\n\n${strings.isZh ? "当前云录制仍在进行或状态未确认。结束直播前会尝试停止录制；如需下载，请先停止录制并保存 MP4。" : "Cloud recording may still be running. Ending the live will first attempt to stop it. To keep the MP4, stop and download before leaving."}'
                          : strings.endLiveConfirmation
                    : strings.leaveRoomConfirmation,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(strings.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(host ? strings.endLive : strings.leave),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  void _openMobileSheet(
    _LiveSidePanel panel,
    RealtimeRoomUiController controller,
  ) {
    final strings = RealtimeStrings.of(context);
    unawaited(
      showRealtimeRoomDrawer<void>(
        context,
        title: panel == _LiveSidePanel.chat
            ? strings.chat
            : strings.participants,
        icon: panel == _LiveSidePanel.chat
            ? Icons.chat_bubble_rounded
            : Icons.people_alt_rounded,
        child: RealtimeRoomUiScope(
          room: widget.room,
          controller: controller,
          child: widget.tools.hasSidebarConfiguration
              ? RealtimeClassroomSidePanel(
                  tools: widget.tools,
                  showChat: widget.showChat,
                  showClassroom: false,
                  initialTabId: panel == _LiveSidePanel.chat
                      ? RealtimeWorkspaceTab.chat
                      : RealtimeWorkspaceTab.people,
                )
              : panel == _LiveSidePanel.chat
              ? const RealtimeChatPanel()
              : const RealtimeManagedParticipantList(),
        ),
      ),
    );
  }

  Future<void> _openTeachingTools(BuildContext context) async {
    final session = widget.room.teachingTools;
    if (session == null) return;
    await _withModalOcclusion(
      () => showRealtimeTeachingToolsSheet(
        context,
        session: session,
        tools: widget.tools,
      ),
    );
  }

  void _openHostToolsSheet(BuildContext context) {
    unawaited(
      showRealtimeHostToolsBottomSheet(
        context,
        room: widget.room,
        imagePresetsFuture: _presets,
        extraTools: [RealtimeRecordingButton(room: widget.room)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _preparing,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  RealtimeStrings.of(
                    context,
                  ).displayRealtimeError(snapshot.error!),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _preparing = _prepare();
                  }),
                  child: Text(RealtimeStrings.of(context).runAgain),
                ),
              ],
            ),
          ),
        );
      }
      return RealtimeRoomUiScope(
        room: widget.room,
        onActionError: _showActionError,
        child: MediaPlatformViewOcclusion(
          occluded: _modalOcclusionCount > 0,
          child: RealtimeScreenCaptureGuard(
            room: widget.room,
            enabled: widget.preventScreenCapture,
            onLeaveRequested: _onLeft,
            child: Scaffold(
              backgroundColor: RealtimeUiTokens.background,
              body: RealtimeAmbientBackground(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = RealtimeBreakpoints.isWide(
                          context,
                          constraints.maxWidth,
                        );
                        final isHost = RealtimePresentationRole.forLive(
                          widget.room.media.role,
                        ).canShowLiveHostTools;
                        final strings = RealtimeStrings.of(context);
                        final isDark =
                            Theme.of(context).brightness == Brightness.dark;

                        if (_cleanScreen) {
                          return GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: () => setState(() => _cleanScreen = false),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                StreamBuilder<void>(
                                  stream: _sharedContentUpdates,
                                  builder: (context, _) {
                                    final shared = MeetingSharedContent(
                                      room: widget.room,
                                      snapshot: widget.room.snapshot,
                                      showClassroom: false,
                                    );
                                    if (shared.mode ==
                                            SharedContentMode.screen ||
                                        shared.mode ==
                                            SharedContentMode.whiteboard) {
                                      return shared.buildMain(
                                        context,
                                        withAnnotations: true,
                                        whiteboardToolsController:
                                            _whiteboardTools,
                                      );
                                    }
                                    return RealtimeLiveVideoStage(
                                      fit: _liveVideoFitOverride,
                                    );
                                  },
                                ),
                                if (widget.showLiveInteractions &&
                                    widget.room.liveInteractions != null)
                                  Positioned(
                                    left: 16,
                                    right: 16,
                                    bottom: 24,
                                    child: IgnorePointer(
                                      child: LiveGiftBanner(
                                        session: widget.room.liveInteractions!,
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  top: 16,
                                  right: 16,
                                  child: SafeArea(
                                    child: RealtimePill(
                                      label: strings.exitCleanScreen,
                                      icon: Icons.fullscreen_exit_rounded,
                                      foreground: isDark
                                          ? Colors.white
                                          : RealtimeUiTokens.text,
                                      background: isDark
                                          ? Colors.black.withValues(alpha: 0.65)
                                          : Colors.white.withValues(
                                              alpha: 0.85,
                                            ),
                                      borderColor: isDark
                                          ? Colors.white.withValues(alpha: 0.35)
                                          : RealtimeUiTokens.border,
                                      onTap: () =>
                                          setState(() => _cleanScreen = false),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        return RealtimeLiveDesktopStage(
                          tools: widget.tools,
                          showChat: widget.showChat,
                          showLiveInteractions: widget.showLiveInteractions,
                          videoFit: _liveVideoFitOverride,
                          whiteboardToolsController: _whiteboardTools,
                          sharedContentUpdates: _sharedContentUpdates,
                          startedAt: _enteredAt,
                          initialTab: _sidePanel == _LiveSidePanel.members
                              ? 1
                              : 0,
                          onSelectedTab: (index) => setState(
                            () => _sidePanel = index == 1
                                ? _LiveSidePanel.members
                                : _LiveSidePanel.chat,
                          ),
                          onOpenChat: () => _openMobileSheet(
                            _LiveSidePanel.chat,
                            RealtimeRoomUiScope.of(context),
                          ),
                          onViewAudience: wide
                              ? () => setState(
                                  () => _sidePanel = _LiveSidePanel.members,
                                )
                              : () => _openMobileSheet(
                                  _LiveSidePanel.members,
                                  RealtimeRoomUiScope.of(context),
                                ),
                          onToggleVideoFit: () => setState(
                            () => _liveVideoFitOverride =
                                _liveVideoFitOverride == BoxFit.contain
                                ? BoxFit.cover
                                : BoxFit.contain,
                          ),
                          exitAction: RealtimeLeaveButton(
                            iconOnly: !wide,
                            onConfirm: (ctx) => _confirmLeave(ctx),
                            onLeft: _onLeft,
                          ),
                          onToggleCleanScreen: () =>
                              setState(() => _cleanScreen = true),
                          onOpenTeachingTools:
                              widget.showTeachingTools &&
                                  widget.room.teachingTools?.state?.tools !=
                                      null
                              ? () => unawaited(_openTeachingTools(context))
                              : null,
                          messageCenter:
                              widget.showTeachingTools &&
                                  widget.room.teachingTools != null
                              ? _messageCenter
                              : null,
                          onOpenHostTools: isHost
                              ? () => _openHostToolsSheet(context)
                              : null,
                          topTrailingActions: [
                            if (widget.header != null) widget.header!,
                            if (widget.showProvider && wide)
                              Text(widget.room.providerId),
                          ],
                        );
                      },
                    ),
                    Positioned(
                      top: 90,
                      left: 12,
                      right: 12,
                      child: SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.room.liveInteractions != null)
                              const RealtimeLiveCohostNotice(),
                            RealtimeRoomEventOverlay(
                              room: widget.room,
                              roomMode: MediaRoomMode.broadcast,
                              showClassroom: false,
                              showTeachingTools: widget.showTeachingTools,
                              messageCenter: _messageCenter,
                              publishTools: widget.tools.publishTools,
                            ),
                          ],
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
    },
  );
}
