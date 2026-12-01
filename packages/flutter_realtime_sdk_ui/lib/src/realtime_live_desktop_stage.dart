import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';
import 'package:flutter_realtime_sdk_runtime/flutter_realtime_sdk_runtime.dart';
import 'package:flutter_realtime_live_preset/flutter_realtime_live_preset.dart';
import 'package:flutter_realtime_shared_content_preset/flutter_realtime_shared_content_preset.dart';
import 'package:flutter_realtime_whiteboard_ui/flutter_realtime_whiteboard_ui.dart';
import 'package:flutter_realtime_room_ui/flutter_realtime_room_ui.dart'
    show RealtimeConnectionIndicator, RealtimeRoomUiAction;

import 'meeting_shared_content.dart';
import 'realtime_dock_microphone_button.dart';
import 'realtime_dock_camera_button.dart';
import 'realtime_dock_item.dart';
import 'realtime_room_action_button.dart';
import 'realtime_live_gift_banner.dart';
import 'realtime_live_gift_button.dart';
import 'realtime_live_hearts_overlay.dart';
import 'realtime_live_like_button.dart';
import 'realtime_live_media_controls.dart';
import 'realtime_live_video_stage.dart';
import 'realtime_meeting_dock.dart';
import 'realtime_meeting_rail.dart';
import 'realtime_meeting_sidebar.dart';
import 'realtime_meeting_timer_badge.dart';
import 'realtime_meeting_top_bar.dart';
import 'realtime_recording_badge.dart';
import 'realtime_room_shell.dart';
import 'room_chat_components.dart';
import 'room_event_overlay.dart';
import 'room_ui_controller.dart';
import 'realtime_room_tools.dart';
import 'realtime_classroom_side_panel.dart';

/// Responsive live workspace built on exactly the same room frame as Meeting.
/// Provider and role capabilities still control every live-only action.
class RealtimeLiveDesktopStage extends StatelessWidget {
  const RealtimeLiveDesktopStage({
    super.key,
    this.showChat = true,
    this.showLiveInteractions = true,
    this.videoFit,
    this.onExit,
    this.exitAction,
    this.onToggleCleanScreen,
    this.onToggleVideoFit,
    this.customChatPanel,
    this.customGiftPanel,
    this.topTrailingActions,
    this.onViewAudience,
    this.onOpenChat,
    this.onOpenHostTools,
    this.onOpenTeachingTools,
    this.messageCenter,
    this.onOpenDisplayOptions,
    this.liveDuration,
    this.startedAt,
    this.initialTab = 0,
    this.onSelectedTab,
    this.whiteboardToolsController,
    this.sharedContentUpdates,
    this.tools = const RealtimeRoomTools(),
  });

  final bool showChat;
  final bool showLiveInteractions;
  final BoxFit? videoFit;
  final VoidCallback? onExit;
  final Widget? exitAction;
  final VoidCallback? onToggleCleanScreen;
  final VoidCallback? onToggleVideoFit;
  final Widget? customChatPanel;
  final Widget? customGiftPanel;
  final List<Widget>? topTrailingActions;
  final VoidCallback? onViewAudience;
  final VoidCallback? onOpenChat;
  final VoidCallback? onOpenHostTools;
  final VoidCallback? onOpenTeachingTools;
  final RealtimeRoomMessageCenterController? messageCenter;

  /// Backward-compatible hook for callers still providing a single display
  /// settings action. Prefer the individual rail actions instead.
  @Deprecated('Use onToggleVideoFit, onToggleCleanScreen and onOpenHostTools')
  final VoidCallback? onOpenDisplayOptions;
  final Duration? liveDuration;
  final DateTime? startedAt;
  final int initialTab;
  final ValueChanged<int>? onSelectedTab;
  final WhiteboardToolsController? whiteboardToolsController;
  final Stream<void>? sharedContentUpdates;
  final RealtimeRoomTools tools;

  @override
  Widget build(BuildContext context) {
    final controller = RealtimeRoomUiScope.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final room = controller.room;
        final style = RealtimeStyle.of(context);
        final strings = RealtimeStrings.of(context);
        final isHost = room.media.role == MediaRole.host;
        final canPublishMedia = room.media.role != MediaRole.viewer;
        final participants = controller.snapshot.participants;
        final host = isHost
            ? controller.snapshot.localParticipant
            : controller.snapshot.remoteParticipants.firstOrNull;
        final members = participants
            .map(
              (p) => RealtimeMeetingMemberItem(
                id: p.id,
                name: p.displayName.isEmpty ? p.id : p.displayName,
                avatarUrl: p.avatarUrl,
                roleTitle: p.isLocal ? (strings.isZh ? '我' : 'You') : null,
                isMuted: p.isMuted,
                isVideoOff: !p.isVideoEnabled,
                isSpeaking: p.isSpeaking,
              ),
            )
            .toList(growable: false);

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final wide = RealtimeBreakpoints.isWide(context, width);
            final compact = width < RealtimeBreakpoints.compactMaxWidth;
            final liveEnabled =
                showLiveInteractions && room.liveInteractions != null;
            final hasChat = showChat && room.chat != null;

            final actions = <RealtimeMeetingRailItem>[
              if (hasChat)
                RealtimeMeetingRailItem(
                  icon: Icons.chat_bubble_outline_rounded,
                  tooltip: strings.chat,
                  active: initialTab == 0,
                  onPressed: wide ? () => onSelectedTab?.call(0) : onOpenChat,
                ),
              RealtimeMeetingRailItem(
                icon: Icons.people_outline_rounded,
                tooltip: strings.participants,
                active: initialTab == 1,
                badgeCount: participants.length,
                onPressed: wide ? () => onSelectedTab?.call(1) : onViewAudience,
              ),
              if (onOpenTeachingTools != null)
                RealtimeMeetingRailItem(
                  icon: Icons.build_outlined,
                  tooltip: strings.isZh ? '教学工具' : 'Teaching tools',
                  showBadgeDot: controller.pendingTeachingActionCount > 0,
                  onPressed: onOpenTeachingTools,
                ),
              if (onToggleVideoFit != null ||
                  onToggleCleanScreen != null ||
                  (isHost && onOpenHostTools != null))
                const RealtimeMeetingRailItem.divider(),
              if (onToggleVideoFit != null)
                RealtimeMeetingRailItem(
                  icon: videoFit == BoxFit.contain
                      ? Icons.crop_free_rounded
                      : Icons.fit_screen_rounded,
                  tooltip: videoFit == BoxFit.contain
                      ? strings.fillLiveScreen
                      : strings.showFullVideo,
                  onPressed: onToggleVideoFit,
                ),
              if (onToggleCleanScreen != null)
                RealtimeMeetingRailItem(
                  icon: Icons.fullscreen_rounded,
                  tooltip: strings.isZh ? '清屏' : 'Hide controls',
                  onPressed: onToggleCleanScreen,
                ),
              if (isHost && onOpenHostTools != null)
                RealtimeMeetingRailItem(
                  icon: Icons.tune_rounded,
                  tooltip: strings.isZh ? '主播工具' : 'Host tools',
                  badgeCount: controller.pendingCohostRequests.length,
                  onPressed: onOpenHostTools,
                ),
              if (onToggleVideoFit == null &&
                  onToggleCleanScreen == null &&
                  onOpenHostTools == null &&
                  onOpenDisplayOptions != null)
                RealtimeMeetingRailItem(
                  icon: Icons.tune_rounded,
                  tooltip: strings.isZh ? '显示设置' : 'Display settings',
                  onPressed: onOpenDisplayOptions,
                ),
              for (final tool in tools.actionsFor(
                RealtimeRoomToolPlacement.rail,
                controller,
              ))
                tool.buildRail(context, controller),
            ];

            final header = RealtimeMeetingTopBar(
              title: room.media.roomCode,
              subtitle: host?.displayName.isNotEmpty == true
                  ? host!.displayName
                  : strings.liveRoom,
              compact: !wide,
              statusWidgets: [
                RealtimeStatusPill(
                  label: strings.liveStatus,
                  tone: RealtimeStatusTone.live,
                  showDot: true,
                  blink: true,
                ),
                if (startedAt != null)
                  RealtimeMeetingTimerBadge(
                    startedAt: startedAt!,
                    live: true,
                    active: !controller.snapshot.state.isTerminal,
                  )
                else if (liveDuration != null)
                  RealtimeStatusPill(
                    label: _formatDuration(liveDuration!),
                    tone: RealtimeStatusTone.live,
                  ),
                RealtimeRecordingBadge(room: room, compact: true),
                if (wide) const RealtimeConnectionIndicator(),
              ],
              audienceNames: wide
                  ? participants
                        .map(
                          (p) => p.displayName.isEmpty ? p.id : p.displayName,
                        )
                        .toList(growable: false)
                  : const [],
              audienceCount: wide ? participants.length : null,
              trailingActions: [
                if (wide && onViewAudience != null)
                  IconButton.outlined(
                    tooltip: strings.participants,
                    onPressed: onViewAudience,
                    style: IconButton.styleFrom(
                      foregroundColor: style.textSecondary,
                      side: BorderSide(color: style.border),
                      minimumSize: const Size(44, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          RealtimeUiTokens.controlRadius,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.people_outline_rounded, size: 19),
                  ),
                ...?topTrailingActions,
                if (exitAction != null)
                  exitAction!
                else if (onExit != null)
                  IconButton.filled(
                    tooltip: strings.leave,
                    onPressed: onExit,
                    icon: const Icon(Icons.call_end_rounded),
                  ),
              ],
            );

            final stage = Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 8 : 12,
                8,
                compact ? 8 : 12,
                8,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  RealtimeUiTokens.stageRadius,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: style.tile,
                    border: Border.all(color: style.border),
                    borderRadius: BorderRadius.circular(
                      RealtimeUiTokens.stageRadius,
                    ),
                  ),
                  child: StreamBuilder<void>(
                    stream:
                        sharedContentUpdates ??
                        room.sharedContent?.stageUpdates,
                    builder: (context, _) => ListenableBuilder(
                      listenable: controller,
                      builder: (context, _) {
                        final shared = MeetingSharedContent(
                          room: room,
                          snapshot: controller.snapshot,
                          showClassroom: false,
                        );
                        final isSharedMode =
                            shared.mode == SharedContentMode.whiteboard ||
                            shared.mode == SharedContentMode.screen;
                        final canEditWhiteboard =
                            shared.mode == SharedContentMode.whiteboard &&
                            room.sharedContent?.whiteboard.state?.canEdit ==
                                true &&
                            whiteboardToolsController != null;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            if (isSharedMode)
                              shared.buildMain(
                                context,
                                withAnnotations: true,
                                whiteboardToolsController:
                                    whiteboardToolsController,
                              )
                            else
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onDoubleTap: !liveEnabled
                                    ? null
                                    : () {
                                        for (var i = 0; i < 2; i++) {
                                          unawaited(
                                            controller
                                                .sendLiveLike()
                                                .catchError(
                                                  controller.reportActionError,
                                                ),
                                          );
                                        }
                                      },
                                child: RealtimeLiveVideoStage(fit: videoFit),
                              ),
                            if (isSharedMode && !compact)
                              Positioned(
                                top: 12,
                                right: 12,
                                width: 148,
                                height: 92,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    RealtimeUiTokens.compactRadius,
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                    ),
                                    child: const RealtimeLiveVideoStage(
                                      fit: BoxFit.cover,
                                      showNameTag: true,
                                    ),
                                  ),
                                ),
                              ),
                            if (canEditWhiteboard)
                              Positioned(
                                top: 16,
                                left: 12,
                                child: WhiteboardToolRail(
                                  session: room.sharedContent!.whiteboard,
                                  controller: whiteboardToolsController!,
                                ),
                              ),
                            if (liveEnabled) ...[
                              const Positioned(
                                right: 16,
                                bottom: 12,
                                width: 120,
                                height: 210,
                                child: IgnorePointer(
                                  child: RealtimeLiveHeartsOverlay(),
                                ),
                              ),
                              const Positioned(
                                left: 16,
                                right: 16,
                                bottom: 16,
                                child: IgnorePointer(
                                  child: Align(
                                    alignment: Alignment.bottomLeft,
                                    child: RealtimeLiveGiftBanner(),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            );

            final dock = Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 8 : 12,
                0,
                compact ? 8 : 12,
                compact ? 8 : 10,
              ),
              child: RealtimeMeetingDock(
                showLabels: false,
                pinnedMediaCount: 3,
                mediaGroup: [
                  if (canPublishMedia && controller.canUseMicrophone)
                    const RealtimeDockMicrophoneButton(showLabel: false),
                  if (canPublishMedia && controller.canUseCamera)
                    const RealtimeDockCameraButton(showLabel: false),
                  if (canPublishMedia &&
                      controller.canUseCamera &&
                      controller.canSwitchCamera)
                    RealtimeRoomActionButton(
                      action: RealtimeRoomUiAction.switchCamera,
                      builder: (context, onPressed, active, pending) =>
                          RealtimeDockItem(
                            icon: Icons.cameraswitch_outlined,
                            label: strings.flipCamera,
                            showLabel: false,
                            isLoading: pending,
                            onPressed: onPressed,
                          ),
                    ),
                ],
                collaborationGroup: [
                  for (final tool in tools.actionsFor(
                    RealtimeRoomToolPlacement.dock,
                    controller,
                  ))
                    tool.buildDock(context, controller),
                  if (controller.canRequestCohost)
                    RealtimeLiveCohostButton(compact: compact),
                  if (liveEnabled && !wide) ...[
                    if (customGiftPanel != null)
                      customGiftPanel!
                    else
                      const RealtimeLiveGiftButton(),
                    const RealtimeLiveLikeButton(iconOnly: true),
                  ],
                ],
              ),
            );

            Widget rail({required bool horizontal}) {
              final center = messageCenter;
              if (center == null) {
                return RealtimeMeetingRail(
                  horizontal: horizontal,
                  items: actions,
                );
              }
              return ValueListenableBuilder<int>(
                valueListenable: center,
                builder: (context, unread, _) => RealtimeMeetingRail(
                  horizontal: horizontal,
                  items: [
                    ...actions.take(hasChat ? 2 : 1),
                    RealtimeMeetingRailItem(
                      icon: Icons.notifications_outlined,
                      tooltip: strings.isZh ? '直播消息' : 'Live messages',
                      badgeCount: unread,
                      onPressed: center.open,
                    ),
                    ...actions.skip(hasChat ? 2 : 1),
                  ],
                ),
              );
            }

            final liveChatPanel =
                customChatPanel ??
                Column(
                  children: [
                    Expanded(
                      child: hasChat
                          ? const RealtimeChatPanel(timelineStyle: true)
                          : const SizedBox.shrink(),
                    ),
                    if (liveEnabled)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (customGiftPanel != null)
                              customGiftPanel!
                            else
                              const RealtimeLiveGiftButton(),
                            const SizedBox(width: 8),
                            const RealtimeLiveLikeButton(),
                          ],
                        ),
                      ),
                  ],
                );
            return RealtimeRoomShell(
              compact: compact,
              header: header,
              tabletRail: !wide ? rail(horizontal: true) : null,
              desktopRail: wide ? rail(horizontal: false) : null,
              stage: stage,
              dock: dock,
              sidebar: wide
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: style.surface,
                        border: Border(left: BorderSide(color: style.border)),
                      ),
                      child: tools.hasSidebarConfiguration
                          ? RealtimeClassroomSidePanel(
                              tools: tools,
                              showChat: hasChat,
                              showClassroom: false,
                              initialTabId: hasChat && initialTab == 0
                                  ? RealtimeWorkspaceTab.chat
                                  : RealtimeWorkspaceTab.people,
                              chatPanel: liveChatPanel,
                            )
                          : RealtimeMeetingSidebar(
                              members: members,
                              showChat: hasChat,
                              initialTab: hasChat ? initialTab : 1,
                              onTabChanged: onSelectedTab,
                              chatWidget: liveChatPanel,
                              membersWidget:
                                  const RealtimeManagedParticipantList(),
                            ),
                    )
                  : null,
            );
          },
        );
      },
    );
  }

  String _formatDuration(Duration duration) {
    final h = duration.inHours;
    final m = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}
