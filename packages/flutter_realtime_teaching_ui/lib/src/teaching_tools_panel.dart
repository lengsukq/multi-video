import 'package:flutter/material.dart';
import 'package:flutter_realtime_teaching_core/flutter_realtime_teaching_core.dart';
import 'classroom_tools_panel.dart';
import 'classroom_tool_kind.dart';

/// Composable tools surface for any room with an authoritative teaching session.
/// The room integration, not this widget, starts and disposes the session.
class TeachingToolsPanel extends StatelessWidget {
  const TeachingToolsPanel({
    super.key,
    required this.session,
    this.showHeader = false,
    this.onClose,
    this.onActionError,
    this.focusedActivityId,
    this.publishTools = ClassroomToolKind.values,
  });

  final TeachingToolSession session;
  final bool showHeader;
  final VoidCallback? onClose;
  final ValueChanged<RealtimeException>? onActionError;
  final String? focusedActivityId;
  final List<ClassroomToolKind> publishTools;

  @override
  Widget build(BuildContext context) => ClassroomToolsPanel(
    key: ObjectKey(session),
    classroom: session,
    showHeader: showHeader,
    onClose: onClose,
    onActionError: onActionError,
    focusedActivityId: focusedActivityId,
    publishTools: publishTools,
  );
}
