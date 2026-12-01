import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_realtime_sdk_runtime/flutter_realtime_sdk_runtime.dart';
import 'package:flutter_realtime_classroom_ui/flutter_realtime_classroom_ui.dart';

import 'realtime_dock_item.dart';
import 'realtime_meeting_rail.dart';
import 'room_ui_controller.dart';

enum RealtimeRoomToolPlacement { dock, rail }

typedef RealtimeToolPredicate = bool Function(RealtimeRoomUiController);
typedef RealtimeToolBuilder =
    Widget Function(BuildContext context, RealtimeRoomUiController controller);
typedef RealtimeToolCallback =
    FutureOr<void> Function(
      BuildContext context,
      RealtimeRoomUiController controller,
    );

/// A host-owned action. The SDK supplies presentation, pending state and error
/// routing; the application supplies business behavior and server authorization.
class RealtimeRoomTool {
  const RealtimeRoomTool({
    required this.id,
    required this.label,
    required this.icon,
    required this.onActivate,
    this.placement = RealtimeRoomToolPlacement.rail,
    this.requiredFeatures = const [],
    this.visibleWhen,
    this.enabledWhen,
  });
  final String id;
  final String Function(BuildContext) label;
  final IconData icon;
  final RealtimeToolCallback onActivate;
  final RealtimeRoomToolPlacement placement;
  final List<RealtimeFeatureKey<Object>> requiredFeatures;
  final RealtimeToolPredicate? visibleWhen, enabledWhen;

  bool isVisible(RealtimeRoomUiController controller) =>
      requiredFeatures.every(
        (key) => controller.room.features.get(key) != null,
      ) &&
      (visibleWhen?.call(controller) ?? true);

  bool isEnabled(RealtimeRoomUiController controller) =>
      !controller.isDisposed &&
      !controller.snapshot.state.isTerminal &&
      isVisible(controller) &&
      (enabledWhen?.call(controller) ?? true);

  VoidCallback? _callback(
    BuildContext context,
    RealtimeRoomUiController controller,
  ) {
    if (!isEnabled(controller) || controller.isToolPending(id)) return null;
    return () {
      if (!context.mounted || !isEnabled(controller)) return;
      unawaited(
        controller.executeTool(id, () => onActivate(context, controller)),
      );
    };
  }

  Widget buildDock(BuildContext context, RealtimeRoomUiController controller) =>
      RealtimeDockItem(
        key: ValueKey('room-tool-$id'),
        icon: icon,
        label: label(context),
        showLabel: false,
        isLoading: controller.isToolPending(id),
        onPressed: _callback(context, controller),
      );

  RealtimeMeetingRailItem buildRail(
    BuildContext context,
    RealtimeRoomUiController controller,
  ) => RealtimeMeetingRailItem(
    icon: icon,
    tooltip: label(context),
    onPressed: _callback(context, controller),
  );
}

/// A stable tab identity with a lazily built host-owned widget. Builders run
/// under the existing room scope, never create or own another RTC session.
class RealtimeRoomToolTab {
  const RealtimeRoomToolTab({
    required this.id,
    required this.label,
    required this.icon,
    required this.builder,
    this.requiredFeatures = const [],
    this.visibleWhen,
  });
  final String id;
  final String Function(BuildContext) label;
  final IconData icon;
  final RealtimeToolBuilder builder;
  final List<RealtimeFeatureKey<Object>> requiredFeatures;
  final RealtimeToolPredicate? visibleWhen;

  bool isVisible(RealtimeRoomUiController controller) =>
      requiredFeatures.every(
        (key) => controller.room.features.get(key) != null,
      ) &&
      (visibleWhen?.call(controller) ?? true);
}

/// Per-view composition configuration. Null tab orders preserve defaults and
/// append extensions; explicit orders are allow-lists. Built-in tab IDs are
/// stable, independent of localization. Custom tabs can replace a default by
/// using its ID. Use unique namespaced IDs for unrelated custom entries.
///
/// Publish tools control *creation UI*, not backend permissions or visibility
/// of already published activities. Server authorization remains mandatory.
class RealtimeRoomTools {
  const RealtimeRoomTools({
    this.actions = const [],
    this.teachingTabs = const [],
    this.teachingTabOrder,
    this.publishTools = ClassroomToolKind.values,
    this.sidebarTabs = const [],
    this.sidebarTabOrder,
  });

  static const toolsTab = 'teaching.tools';
  static const notesTab = 'teaching.notes';
  static const questionsTab = 'teaching.questions';
  static const sidebarChatTab = 'sidebar.chat';
  static const sidebarPeopleTab = 'sidebar.people';
  static const sidebarClassroomTab = 'sidebar.classroom';
  static const sidebarRecordingTab = 'sidebar.recording';
  static const sidebarNotesTab = 'sidebar.notes';
  final List<RealtimeRoomTool> actions;
  final List<RealtimeRoomToolTab> teachingTabs, sidebarTabs;
  final List<String>? teachingTabOrder;
  final List<String>? sidebarTabOrder;
  final List<ClassroomToolKind> publishTools;

  bool get hasSidebarConfiguration =>
      sidebarTabs.isNotEmpty || sidebarTabOrder != null;

  Iterable<RealtimeRoomTool> actionsFor(
    RealtimeRoomToolPlacement placement,
    RealtimeRoomUiController controller,
  ) sync* {
    final seen = <String>{};
    for (final action in actions) {
      if (action.id.isEmpty || !seen.add(action.id)) {
        throw ArgumentError('Duplicate or empty room tool ID: ${action.id}');
      }
      if (action.placement == placement && action.isVisible(controller)) {
        yield action;
      }
    }
  }

  List<RealtimeRoomToolTab> resolveTeachingTabs(
    List<RealtimeRoomToolTab> defaults,
    RealtimeRoomUiController controller,
  ) {
    final entries = {for (final tab in defaults) tab.id: tab};
    final seen = <String>{};
    for (final tab in teachingTabs) {
      if (tab.id.isEmpty || !seen.add(tab.id)) {
        throw ArgumentError('Duplicate or empty teaching tab ID: ${tab.id}');
      }
      entries[tab.id] = tab;
    }
    final order = teachingTabOrder ?? entries.keys.toList();
    final orderedIds = <String>{};
    return [
      for (final id in order)
        if (orderedIds.add(id) && entries[id]?.isVisible(controller) == true)
          entries[id]!,
    ];
  }

  Iterable<RealtimeRoomToolTab> get registeredSidebarTabs sync* {
    final seen = <String>{};
    for (final tab in sidebarTabs) {
      if (tab.id.isEmpty || !seen.add(tab.id)) {
        throw ArgumentError('Duplicate or empty sidebar tab ID: ${tab.id}');
      }
      yield tab;
    }
  }
}
