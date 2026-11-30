import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_realtime_live_preset/flutter_realtime_live_preset.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';
import 'package:flutter_realtime_room_ui/flutter_realtime_room_ui.dart'
    show RealtimeRoomUiAction;
import 'package:flutter_realtime_sdk_runtime/flutter_realtime_sdk_runtime.dart'
    show MediaRole, RealtimeRoomControls;

import 'room_ui_controller.dart';

/// Persistent requests come from the authoritative live snapshot. Viewer
/// acknowledgements are transient, except while waiting or recovering.
class RealtimeLiveCohostNotice extends StatefulWidget {
  const RealtimeLiveCohostNotice({super.key});

  @override
  State<RealtimeLiveCohostNotice> createState() =>
      _RealtimeLiveCohostNoticeState();
}

class _RealtimeLiveCohostNoticeState extends State<RealtimeLiveCohostNotice> {
  RealtimeRoomUiController? _controller;
  LiveCohostStatus? _previous;
  String? _noticeZh, _noticeEn;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = RealtimeRoomUiScope.of(context);
    if (identical(next, _controller)) return;
    _controller?.removeListener(_changed);
    _timer?.cancel();
    _controller = next;
    _previous = next.liveState?.selfCohostStatus;
    _noticeZh = _noticeEn = null;
    next.addListener(_changed);
  }

  void _changed() {
    if (!mounted) return;
    final controller = _controller!;
    final current = controller.liveState?.selfCohostStatus;
    final previous = _previous;
    _previous = current;
    if (current != previous && current != null) {
      _timer?.cancel();
      _noticeZh = _noticeEn = null;
      if (current == LiveCohostStatus.declined) {
        _noticeZh = '主播暂未同意你的连麦申请';
        _noticeEn = 'The host declined your mic request.';
      } else if (current == LiveCohostStatus.none &&
          previous == LiveCohostStatus.requested) {
        _noticeZh = '连麦申请已取消';
        _noticeEn = 'Mic request canceled.';
      } else if (current == LiveCohostStatus.none &&
          (previous == LiveCohostStatus.active ||
              previous == LiveCohostStatus.approved)) {
        _noticeZh = '连麦已结束，已返回观众模式';
        _noticeEn = 'Co-hosting ended. Returning to audience mode.';
      } else if ((current == LiveCohostStatus.active ||
              current == LiveCohostStatus.approved) &&
          previous != LiveCohostStatus.active &&
          previous != LiveCohostStatus.approved) {
        _noticeZh = '主播已同意连麦';
        _noticeEn = 'The host approved your mic request.';
      }
      if (_noticeZh != null) {
        _timer = Timer(const Duration(seconds: 7), () {
          if (mounted) setState(() => _noticeZh = _noticeEn = null);
        });
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    if (ModalRoute.isCurrentOf(context) == false ||
        controller.liveState?.cohostSupported != true) {
      return const SizedBox.shrink();
    }
    final zh = RealtimeStrings.of(context).isZh;
    final colors = Theme.of(context).colorScheme;
    final host = controller.room.media.role == MediaRole.host;
    final pending = controller.pendingCohostRequests;
    final busy = controller.isPending(RealtimeRoomUiAction.liveCohost);
    Widget? content;
    if (host && pending.isNotEmpty) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_active_outlined, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  zh
                      ? '连麦申请（${pending.length}）'
                      : 'Mic requests (${pending.length})',
                  style: TextStyle(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => unawaited(_openQueue(context, controller)),
                child: Text(zh ? '管理' : 'Manage'),
              ),
            ],
          ),
          _CohostRequestTile(controller: controller, request: pending.first),
        ],
      );
    } else if (!host) {
      final status = controller.selfCohostStatus;
      final approved =
          status == LiveCohostStatus.approved ||
          status == LiveCohostStatus.active;
      final waiting = status == LiveCohostStatus.requested;
      final switching = controller.syncingCohostRole;
      final failed = controller.cohostRoleSwitchFailed;
      final unsupported = approved && !controller.room.canSwitchMediaRole;
      final message = unsupported
          ? (zh
                ? '当前音视频服务不支持连麦切换，请下麦重试其他服务。'
                : 'This media service cannot switch to co-host mode.')
          : failed
          ? (zh ? '连麦角色切换失败，请重试。' : 'Could not switch mic role. Retry.')
          : switching
          ? (zh ? '正在切换连麦状态…' : 'Switching mic role…')
          : waiting
          ? (zh ? '申请已发送，等待主播同意' : 'Request sent. Waiting for the host.')
          : approved && _noticeZh != null
          ? (zh
                ? '主播已同意连麦，你可以使用麦克风和摄像头。'
                : 'Mic approved. Microphone and camera controls are available.')
          : (zh ? _noticeZh : _noticeEn);
      if (message != null) {
        content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (switching)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    failed || unsupported
                        ? Icons.error_outline
                        : waiting
                        ? Icons.hourglass_top_rounded
                        : Icons.info_outline,
                    color: failed || unsupported
                        ? colors.error
                        : colors.primary,
                    size: 20,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(color: colors.onSurface),
                  ),
                ),
                if (!waiting && !switching && !failed && !unsupported)
                  IconButton(
                    tooltip: zh ? '关闭' : 'Dismiss',
                    onPressed: () {
                      _timer?.cancel();
                      setState(() => _noticeZh = _noticeEn = null);
                    },
                    icon: const Icon(Icons.close, size: 18),
                  ),
              ],
            ),
            if (waiting || failed || unsupported)
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  if (failed)
                    TextButton(
                      onPressed: switching
                          ? null
                          : controller.retryCohostMediaRole,
                      child: Text(zh ? '重试切换' : 'Retry'),
                    ),
                  if (waiting || (approved && (failed || unsupported)))
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => unawaited(
                              controller.cancelCohost().catchError(
                                controller.reportActionError,
                              ),
                            ),
                      child: Text(
                        zh
                            ? (waiting ? '撤回申请' : '下麦')
                            : (waiting ? 'Withdraw request' : 'Step down'),
                      ),
                    ),
                ],
              ),
          ],
        );
      }
    }
    if (content == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Semantics(
          liveRegion: true,
          child: Card(
            key: const ValueKey('live-cohost-notice'),
            color: colors.surface,
            elevation: 5,
            margin: const EdgeInsets.only(bottom: 6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openQueue(
    BuildContext context,
    RealtimeRoomUiController controller,
  ) => showDialog<void>(
    context: context,
    builder: (context) {
      final zh = RealtimeStrings.of(context).isZh;
      return AlertDialog(
        title: Text(zh ? '观众连麦管理' : 'Audience Co-Hosts'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: RealtimeLiveCohostQueue(controller: controller),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(zh ? '关闭' : 'Close'),
          ),
        ],
      );
    },
  );
}

/// Shared queue for the main-stage reminder and the host tools panel.
class RealtimeLiveCohostQueue extends StatelessWidget {
  const RealtimeLiveCohostQueue({super.key, required this.controller});
  final RealtimeRoomUiController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final zh = RealtimeStrings.of(context).isZh;
      final style = RealtimeStyle.of(context);
      final requests = controller.pendingCohostRequests;
      final guests =
          controller.liveState?.activeCohosts ?? const <LiveCohostMember>[];
      final busy = controller.isPending(RealtimeRoomUiAction.liveCohost);
      if (requests.isEmpty && guests.isEmpty) {
        return Text(
          zh ? '暂无连麦请求或连麦观众' : 'No co-host requests or active guests',
          style: TextStyle(color: style.textMuted),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final request in requests)
            _CohostRequestTile(
              key: ValueKey(request.userId),
              controller: controller,
              request: request,
            ),
          for (final guest in guests)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${guest.displayName.isEmpty ? guest.userId : guest.displayName} · ${zh ? '连麦中' : 'On mic'}',
                    style: TextStyle(
                      color: style.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => unawaited(
                              controller
                                  .respondCohost(guest.userId, 'end')
                                  .catchError(controller.reportActionError),
                            ),
                      child: Text(zh ? '下麦' : 'Remove'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _CohostRequestTile extends StatelessWidget {
  const _CohostRequestTile({
    super.key,
    required this.controller,
    required this.request,
  });
  final RealtimeRoomUiController controller;
  final LiveCohostRequest request;

  @override
  Widget build(BuildContext context) {
    final zh = RealtimeStrings.of(context).isZh;
    final colors = Theme.of(context).colorScheme;
    final busy = controller.isPending(RealtimeRoomUiAction.liveCohost);
    final name = request.displayName.isEmpty
        ? request.userId
        : request.displayName;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$name · ${zh ? '申请连麦' : 'Requested mic'}',
            style: TextStyle(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: busy
                    ? null
                    : () => unawaited(
                        controller
                            .respondCohost(request.userId, 'decline')
                            .catchError(controller.reportActionError),
                      ),
                child: Text(zh ? '拒绝' : 'Decline'),
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () => unawaited(
                        controller
                            .respondCohost(request.userId, 'approve')
                            .catchError(controller.reportActionError),
                      ),
                child: Text(zh ? '同意' : 'Approve'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
