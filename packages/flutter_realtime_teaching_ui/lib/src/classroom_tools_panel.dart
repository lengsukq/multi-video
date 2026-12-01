import 'classroom_tool_kind.dart';
import 'teaching_tool_catalog.dart';
import 'classroom_publish_tool_dialog.dart';
import 'classroom_activity_card.dart';
import 'classroom_attendance_panel.dart';
import 'classroom_material_card.dart';
import 'classroom_homework_card.dart';
import 'classroom_notice_card.dart';
import 'classroom_timer_card.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_realtime_teaching_core/flutter_realtime_teaching_core.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';
import 'classroom_strings.dart';

/// Optional SDK UI for the tools extension. All actions delegate to the SDK.
class ClassroomToolsPanel extends StatefulWidget {
  const ClassroomToolsPanel({
    super.key,
    required this.classroom,
    this.showHeader = false,
    this.onClose,
    this.onActionError,
    this.focusedActivityId,
    this.publishTools = ClassroomToolKind.values,
  });

  final TeachingToolSession classroom;
  final bool showHeader;
  final VoidCallback? onClose;
  final ValueChanged<RealtimeException>? onActionError;

  /// An activity opened from a notification is shown first, exactly once.
  final String? focusedActivityId;

  /// Ordered allow-list for creation buttons. Published content remains
  /// accessible to participants; this is not an authorization policy.
  final List<ClassroomToolKind> publishTools;

  @override
  State<ClassroomToolsPanel> createState() => _ClassroomToolsPanelState();
}

enum _TeachingFilter { all, active, notices, resources, attendance }

class _ClassroomToolsPanelState extends State<ClassroomToolsPanel> {
  bool _dialogOpen = false;
  RealtimeException? _error;
  StreamSubscription<Object>? _errors;
  _TeachingFilter _filter = _TeachingFilter.all;

  @override
  void initState() {
    super.initState();
    _subscribeErrors();
  }

  void _subscribeErrors() {
    _errors = widget.classroom.errors.listen((error) {
      _reportError(
        normalizeRealtimeException(error, domain: "classroom.ui.tools"),
      );
    });
  }

  @override
  void didUpdateWidget(covariant ClassroomToolsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.classroom != widget.classroom) {
      observeDetached(_errors?.cancel());
      _error = null;
      _filter = _TeachingFilter.all;
      _subscribeErrors();
    }
    if (oldWidget.focusedActivityId != widget.focusedActivityId) {
      _filter = _TeachingFilter.all;
    }
  }

  @override
  void dispose() {
    observeDetached(_errors?.cancel());
    super.dispose();
  }

  void _reportError(RealtimeException error) {
    widget.onActionError?.call(error);
    if (mounted && !_dialogOpen) setState(() => _error = error);
  }

  Future<void> _publish(ClassroomToolKind kind) async {
    if (_dialogOpen ||
        !widget.publishTools.contains(kind) ||
        widget.classroom.state?.canPublishTeachingTools != true) {
      return;
    }
    setState(() => _dialogOpen = true);
    final strings = ClassroomStrings.of(context);
    try {
      await showDialog<void>(
        context: context,
        useRootNavigator: true,
        builder: (ctx) => ClassroomPublishToolDialog(
          kind: kind,
          classroom: widget.classroom,
          strings: strings,
          onActionError: _reportError,
        ),
      );
    } finally {
      if (mounted) setState(() => _dialogOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<TeachingToolSnapshot>(
    stream: widget.classroom.states,
    initialData: widget.classroom.state,
    builder: (context, snapshot) {
      final state = snapshot.data;
      final tools = state?.tools;
      if (state == null) {
        return const Center(child: CircularProgressIndicator());
      }
      if (tools == null) {
        return Center(
          child: Text(ClassroomStrings.of(context).t('toolsUnavailable')),
        );
      }
      final s = ClassroomStrings.of(context);
      final style = RealtimeStyle.of(context);
      final timer = tools.timer;
      final focused = tools.activities
          .where((activity) => activity.id == widget.focusedActivityId)
          .firstOrNull;
      final active = tools.activities.where((a) => !a.closed).toList();
      final archived = tools.activities.where((a) => a.closed).toList();
      final activeCount =
          active.length +
          (timer != null && timer.remaining() > Duration.zero ? 1 : 0);
      final filters = <(_TeachingFilter, String, int)>[
        (
          _TeachingFilter.all,
          s.t('filterAll'),
          tools.activities.length +
              tools.notices.length +
              tools.homework.length +
              tools.materials.length +
              (timer == null ? 0 : 1),
        ),
        (_TeachingFilter.active, s.t('activeItems'), activeCount),
        (
          _TeachingFilter.notices,
          s.t('publishedNotices'),
          tools.notices.length,
        ),
        (
          _TeachingFilter.resources,
          s.t('resources'),
          tools.homework.length + tools.materials.length,
        ),
        (
          _TeachingFilter.attendance,
          s.t('attendanceShort'),
          state.attendance.length,
        ),
      ];
      bool includes(_TeachingFilter filter) =>
          _filter == _TeachingFilter.all || _filter == filter;
      final isEmpty =
          tools.notices.isEmpty &&
          tools.homework.isEmpty &&
          tools.materials.isEmpty &&
          tools.activities.isEmpty &&
          timer == null;

      return LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 480;
          return Column(
            children: [
              if (widget.showHeader) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 12, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: style.primarySubtle,
                          borderRadius: BorderRadius.circular(
                            RealtimeUiTokens.compactRadius,
                          ),
                          border: Border.all(color: style.primaryBorder),
                        ),
                        child: Icon(
                          Icons.widgets_outlined,
                          color: style.text,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        // Both labels must remain available at 200% text size.
                        // A single Row forced the role pill out of 320px sheets.
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              s.t('tools'),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: style.text,
                                letterSpacing: -0.2,
                              ),
                            ),
                            RealtimePill(
                              label: s.t(
                                state.canPublishTeachingTools
                                    ? 'teacherRole'
                                    : 'studentRole',
                              ),
                              foreground: state.canPublishTeachingTools
                                  ? style.primary
                                  : style.textMuted,
                              background: state.canPublishTeachingTools
                                  ? style.primarySubtle
                                  : style.surfaceSubtle,
                              borderColor: state.canPublishTeachingTools
                                  ? style.primaryBorder
                                  : style.border,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        color: style.textMuted,
                        splashRadius: 18,
                        onPressed:
                            widget.onClose ??
                            () => Navigator.maybeOf(context)?.pop(),
                      ),
                    ],
                  ),
                ),
                Divider(color: style.border, height: 1),
              ],
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 10 : 16,
                    12,
                    compact ? 10 : 16,
                    24,
                  ),
                  children: [
                    if (_error != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: style.dangerSubtle,
                          borderRadius: BorderRadius.circular(
                            RealtimeUiTokens.compactRadius,
                          ),
                          border: Border.all(
                            color: style.danger.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 18,
                              color: style.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$_error',
                                style: TextStyle(
                                  color: style.danger,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (focused != null)
                      ClassroomActivityCard(
                        key: ValueKey(focused.id),
                        activity: focused,
                        state: state,
                        classroom: widget.classroom,
                        onActionError: _reportError,
                      ),
                    if (state.canPublishTeachingTools &&
                        widget.publishTools.isNotEmpty) ...[
                      _section(s.t('quickTools'), s.t('quickToolsHint'), style),
                      _TeachingLauncher(
                        strings: s,
                        onSelected: _dialogOpen ? null : _publish,
                        kinds: widget.publishTools,
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (!isEmpty || state.attendance.isNotEmpty) ...[
                      _section(
                        s.t('publishedItems'),
                        s.t('publishedItemsHint'),
                        style,
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final (filter, label, count) in filters)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 6,
                                ),
                                child: ChoiceChip(
                                  key: ValueKey(
                                    'teaching-filter-${filter.name}',
                                  ),
                                  label: Text(
                                    filter == _TeachingFilter.all
                                        ? label
                                        : '$label · $count',
                                  ),
                                  selected: _filter == filter,
                                  showCheckmark: false,
                                  onSelected: (_) =>
                                      setState(() => _filter = filter),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (timer != null &&
                        includes(_TeachingFilter.active) &&
                        (_filter == _TeachingFilter.all ||
                            timer.remaining() > Duration.zero))
                      ClassroomTimerCard(
                        key: ValueKey(timer.endsAt),
                        state: state,
                        timer: timer,
                        classroom: widget.classroom,
                        onActionError: _reportError,
                      ),
                    if (includes(_TeachingFilter.active))
                      for (final activity in [
                        ...active.reversed,
                        if (_filter == _TeachingFilter.all)
                          ...archived.reversed,
                      ].where((a) => a.id != focused?.id))
                        ClassroomActivityCard(
                          key: ValueKey(activity.id),
                          state: state,
                          activity: activity,
                          classroom: widget.classroom,
                          onActionError: _reportError,
                        ),
                    if (includes(_TeachingFilter.notices))
                      for (final notice in tools.notices.reversed)
                        ClassroomNoticeCard(
                          key: ValueKey(notice.id),
                          notice: notice,
                        ),
                    if (includes(_TeachingFilter.resources))
                      for (final homework in tools.homework.reversed)
                        ClassroomHomeworkCard(
                          key: ValueKey(homework.id),
                          homework: homework,
                        ),
                    if (includes(_TeachingFilter.resources) &&
                        tools.materials.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 8),
                        child: Text(
                          s.t('linkOnly'),
                          style: TextStyle(
                            fontSize: 12,
                            color: style.textMuted,
                          ),
                        ),
                      ),
                    ],
                    if (includes(_TeachingFilter.resources))
                      for (final material in tools.materials.reversed)
                        ClassroomMaterialCard(
                          key: ValueKey(material.id),
                          material: material,
                          onActionError: _reportError,
                        ),
                    if ((isEmpty && state.attendance.isEmpty) ||
                        (_filter != _TeachingFilter.all &&
                            filters
                                    .firstWhere((entry) => entry.$1 == _filter)
                                    .$3 ==
                                0))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: RealtimeEmptyState(
                          icon: Icons.widgets_outlined,
                          title: s.t('emptyTools'),
                          subtitle: s.t('emptyToolsDesc'),
                          iconColor: style.text,
                        ),
                      ),
                    if (includes(_TeachingFilter.attendance) &&
                        state.attendance.isNotEmpty)
                      ClassroomAttendancePanel(state: state),
                  ],
                ),
              ),
            ],
          );
        },
      );
    },
  );

  Widget _section(String title, String subtitle, RealtimeStyle style) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: style.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(color: style.textMuted, fontSize: 12),
            ),
          ],
        ),
      );
}

class _TeachingLauncher extends StatelessWidget {
  const _TeachingLauncher({
    required this.strings,
    required this.onSelected,
    required this.kinds,
  });
  final ClassroomStrings strings;
  final ValueChanged<ClassroomToolKind>? onSelected;
  final List<ClassroomToolKind> kinds;

  @override
  Widget build(BuildContext context) {
    final style = RealtimeStyle.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 740 && !largeText
            ? 4
            : width >= 510 && !largeText
            ? 3
            : width >= 280 && !largeText
            ? 2
            : 1;
        const gap = 8.0;
        final itemWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final kind in kinds.toSet())
              SizedBox(
                key: ValueKey('teaching-publish-${kind.name}'),
                width: itemWidth,
                child: RealtimeGlassPressable(
                  borderRadius: 12,
                  onTap: onSelected == null ? null : () => onSelected!(kind),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 64),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: style.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: style.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: kind
                                .accent(style.isDark)
                                .withValues(alpha: .10),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            kind.icon,
                            size: 19,
                            color: kind.accent(style.isDark),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                strings.t(kind.name),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: style.text,
                                ),
                              ),
                              if (itemWidth >= 205 && !largeText)
                                Text(
                                  kind.description(strings.chinese),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: style.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
