import 'package:flutter/material.dart';
import 'package:flutter_realtime_classroom_core/flutter_realtime_classroom_core.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';
import 'classroom_strings.dart';
import 'classroom_time_picker.dart';

class ClassroomHomeworkCard extends StatelessWidget {
  const ClassroomHomeworkCard({super.key, required this.homework});
  final ClassroomHomework homework;
  @override
  Widget build(BuildContext context) {
    final s = ClassroomStrings.of(context);
    final style = RealtimeStyle.of(context);
    final due = homework.dueAt;
    final overdue = due != null && !due.isAfter(DateTime.now());
    return RealtimeCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      radius: RealtimeUiTokens.cardRadius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: RealtimeUiTokens.iosGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(
                    RealtimeUiTokens.compactRadius,
                  ),
                  border: Border.all(
                    color: RealtimeUiTokens.iosGreen.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.assignment_outlined,
                  size: 17,
                  color: RealtimeUiTokens.iosGreen,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  homework.title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: style.text,
                  ),
                ),
              ),
            ],
          ),
          if (due != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(Icons.event_outlined, size: 16, color: style.textMuted),
                Text(
                  '${s.chinese ? '截止时间' : 'Due'}: ${classroomDateTimeLabel(context, due)}',
                  style: TextStyle(color: style.textSecondary, fontSize: 12),
                ),
                if (overdue)
                  RealtimePill(
                    label: s.chinese ? '已截止' : 'Overdue',
                    foreground: style.danger,
                    background: style.dangerSubtle,
                    borderColor: style.danger.withValues(alpha: 0.3),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: style.surfaceSubtle,
              borderRadius: BorderRadius.circular(
                RealtimeUiTokens.compactRadius,
              ),
              border: Border.all(color: style.border),
            ),
            child: SelectableText(
              homework.instructions,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: style.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
