import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_realtime_classroom_ui/flutter_realtime_classroom_ui.dart';
import 'package:flutter_realtime_teaching_preset/flutter_realtime_teaching_preset.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';

import 'realtime_classroom_notes_panel.dart';
import 'realtime_room_ui_overlay.dart';
import 'room_classroom_interactions.dart';
import 'room_ui_controller.dart';
import 'realtime_room_tools.dart';

/// Shared tools workspace. The existing room controller is borrowed by the
/// sheet; notes and questions use the same authoritative room session.
class RealtimeTeachingWorkspace extends StatefulWidget {
  const RealtimeTeachingWorkspace({
    super.key,
    required this.session,
    this.onActionError,
    this.tools = const RealtimeRoomTools(),
  });

  final TeachingToolSession session;
  final ValueChanged<RealtimeException>? onActionError;
  final RealtimeRoomTools tools;

  @override
  State<RealtimeTeachingWorkspace> createState() =>
      _RealtimeTeachingWorkspaceState();
}

class _RealtimeTeachingWorkspaceState extends State<RealtimeTeachingWorkspace>
    with TickerProviderStateMixin {
  TabController? _tabsController;
  List<String> _tabIds = const [];

  TabController? _controllerFor(List<String> ids) {
    if (listEquals(ids, _tabIds)) return _tabsController;
    final previous = _tabsController;
    final selected = previous == null ? null : _tabIds[previous.index];
    final index = selected == null ? -1 : ids.indexOf(selected);
    previous?.dispose();
    _tabIds = ids;
    _tabsController = ids.isEmpty
        ? null
        : TabController(
            length: ids.length,
            vsync: this,
            initialIndex: index < 0 ? 0 : index,
          );
    return _tabsController;
  }

  @override
  void dispose() {
    _tabsController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = RealtimeRoomUiScope.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _buildWorkspace(context, controller),
    );
  }

  Widget _buildWorkspace(
    BuildContext context,
    RealtimeRoomUiController controller,
  ) {
    final zh = RealtimeStrings.of(context).isZh;
    final style = RealtimeStyle.of(context);
    final tabs = widget.tools.resolveTeachingTabs([
      RealtimeRoomToolTab(
        id: RealtimeRoomTools.toolsTab,
        label: (_) => zh ? '互动工具' : 'Tools',
        icon: Icons.widgets_outlined,
        builder: (_, _) => TeachingToolsPanel(
          session: widget.session,
          publishTools: widget.tools.publishTools,
          onActionError: widget.onActionError,
        ),
      ),
      RealtimeRoomToolTab(
        id: RealtimeRoomTools.notesTab,
        label: (_) => zh ? '笔记与纪要' : 'Notes & minutes',
        icon: Icons.edit_note_rounded,
        builder: (_, _) => const RealtimeClassroomNotesPanel(),
      ),
      RealtimeRoomToolTab(
        id: RealtimeRoomTools.questionsTab,
        label: (_) => zh ? '问答' : 'Q&A',
        icon: Icons.forum_outlined,
        builder: (_, _) => const Column(
          children: [
            Expanded(child: RealtimeClassroomQuestions()),
            Padding(
              padding: EdgeInsets.all(8),
              child: RealtimeClassroomQuestionComposer(),
            ),
          ],
        ),
      ),
    ], controller);
    final tabController = _controllerFor(
      tabs.map((tab) => tab.id).toList(growable: false),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: style.primarySubtle,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.dashboard_customize_outlined,
                  color: style.primary,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      zh ? '教学工作台' : 'Teaching workspace',
                      style: TextStyle(
                        color: style.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      zh
                          ? '实时协作 · 房间内同步'
                          : 'Live collaboration · Synced in this room',
                      style: TextStyle(color: style.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: zh ? '关闭' : 'Close',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.maybeOf(context)?.pop(),
              ),
            ],
          ),
        ),
        if (tabController != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Material(
              color: style.surfaceSubtle,
              borderRadius: BorderRadius.circular(13),
              child: TabBar(
                controller: tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerColor: Colors.transparent,
                labelColor: style.primary,
                unselectedLabelColor: style.textSecondary,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: style.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: style.border),
                ),
                indicatorPadding: const EdgeInsets.all(4),
                tabs: [
                  for (final tab in tabs)
                    Tab(
                      child: _WorkspaceTabLabel(
                        icon: tab.icon,
                        label: tab.label(context),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 4),
        Expanded(
          child: tabController == null
              ? Center(child: Text(zh ? '暂无可用工具' : 'No tools available'))
              : TabBarView(
                  controller: tabController,
                  children: [
                    for (final tab in tabs)
                      KeyedSubtree(
                        key: ValueKey(tab.id),
                        child: Builder(
                          builder: (context) =>
                              tab.builder(context, controller),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _WorkspaceTabLabel extends StatelessWidget {
  const _WorkspaceTabLabel({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [Icon(icon, size: 16), const SizedBox(width: 6), Text(label)],
  );
}

/// A responsive teaching surface shared by meeting and broadcast pages.
/// Standalone callers without a room scope can still use the neutral toolkit.
Future<void> showRealtimeTeachingToolsSheet(
  BuildContext context, {
  required TeachingToolSession session,
  ValueChanged<RealtimeException>? onActionError,
  RealtimeRoomTools tools = const RealtimeRoomTools(),
}) async {
  final controller = RealtimeRoomUiScope.maybeOf(context);
  if (controller != null && identical(controller.room.teachingTools, session)) {
    final size = MediaQuery.sizeOf(context);
    if (size.width >= 960 && size.height >= 540) {
      await showRealtimeRoomUiDialog<void>(
        context,
        controller: controller,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: RealtimeStyle.of(context).surface,
          child: SizedBox(
            width: 780,
            height: size.height * .85,
            child: RealtimeTeachingWorkspace(
              session: session,
              onActionError: onActionError,
              tools: tools,
            ),
          ),
        ),
      );
      return;
    }
    await showRealtimeRoomUiBottomSheet<void>(
      context,
      controller: controller,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .85,
        child: RealtimeTeachingWorkspace(
          session: session,
          onActionError: onActionError,
          tools: tools,
        ),
      ),
    );
    return;
  }
  await showRealtimeGlassBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * .75,
      child: TeachingToolsPanel(
        session: session,
        showHeader: true,
        publishTools: tools.publishTools,
        onActionError: onActionError,
        onClose: () => Navigator.maybeOf(sheetContext)?.pop(),
      ),
    ),
  );
}
