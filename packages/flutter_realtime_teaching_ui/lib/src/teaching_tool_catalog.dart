import 'package:flutter/material.dart';
import 'classroom_tool_kind.dart';

/// One visual vocabulary for the launcher and publishing forms.
extension TeachingToolPresentation on ClassroomToolKind {
  IconData get icon => switch (this) {
    ClassroomToolKind.announcement => Icons.campaign_outlined,
    ClassroomToolKind.focus => Icons.center_focus_strong_rounded,
    ClassroomToolKind.homework => Icons.assignment_outlined,
    ClassroomToolKind.materials => Icons.folder_open_outlined,
    ClassroomToolKind.timer => Icons.timer_outlined,
    ClassroomToolKind.quiz => Icons.quiz_outlined,
    ClassroomToolKind.poll => Icons.bar_chart_rounded,
  };

  String description(bool zh) => switch (this) {
    ClassroomToolKind.announcement => zh ? '向全员发送通知' : 'Notify everyone',
    ClassroomToolKind.focus => zh ? '提醒成员集中注意力' : 'Get everyone’s attention',
    ClassroomToolKind.homework =>
      zh ? '发布任务与截止时间' : 'Assign work and deadlines',
    ClassroomToolKind.materials => zh ? '分享学习链接' : 'Share learning links',
    ClassroomToolKind.timer => zh ? '开启同步倒计时' : 'Start a shared countdown',
    ClassroomToolKind.quiz => zh ? '检验学习成果' : 'Check understanding',
    ClassroomToolKind.poll => zh ? '快速收集意见' : 'Collect responses',
  };

  Color accent(bool dark) {
    final pair = switch (this) {
      ClassroomToolKind.announcement => (0xFF3659B8, 0xFF9CB5FF),
      ClassroomToolKind.focus => (0xFF7353B1, 0xFFC3A9F9),
      ClassroomToolKind.homework => (0xFF287449, 0xFF7ED6A0),
      ClassroomToolKind.materials => (0xFF087C83, 0xFF6AD4D6),
      ClassroomToolKind.timer => (0xFFAE611B, 0xFFF5BB79),
      ClassroomToolKind.quiz => (0xFF7353B1, 0xFFC3A9F9),
      ClassroomToolKind.poll => (0xFF3659B8, 0xFF9CB5FF),
    };
    return Color(dark ? pair.$2 : pair.$1);
  }
}
