import 'package:flutter/material.dart';

/// Only whole minutes strictly in the future are offered for a selected day.
/// Recheck on confirmation because a long-open dialog may cross a minute.
List<DateTime> classroomFutureMinutes(DateTime day, DateTime now) {
  final result = <DateTime>[];
  for (var hour = 0; hour < 24; hour++) {
    for (var minute = 0; minute < 60; minute++) {
      final value = DateTime(day.year, day.month, day.day, hour, minute);
      if (value.hour == hour && value.minute == minute && value.isAfter(now)) {
        result.add(value);
      }
    }
  }
  return result;
}

String classroomDateTimeLabel(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final l10n = MaterialLocalizations.of(context);
  return '${l10n.formatCompactDate(local)} · ${l10n.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
}

Future<DateTime?> pickClassroomFutureDateTime(
  BuildContext context, {
  DateTime? initial,
  bool chinese = false,
}) async {
  final now = DateTime.now();
  final today = DateUtils.dateOnly(now);
  final firstDay = classroomFutureMinutes(today, now).isEmpty
      ? DateTime(today.year, today.month, today.day + 1)
      : today;
  final lastDay = DateTime(now.year + 10, 12, 31);
  final defaultDate = initial != null && initial.isAfter(now)
      ? DateUtils.dateOnly(initial.toLocal())
      : firstDay;
  final day = await showDatePicker(
    context: context,
    initialDate: defaultDate.isBefore(firstDay) || defaultDate.isAfter(lastDay)
        ? firstDay
        : defaultDate,
    firstDate: firstDay,
    lastDate: lastDay,
    initialEntryMode: DatePickerEntryMode.calendarOnly,
    helpText: chinese ? '选择截止日期' : 'Select due date',
    selectableDayPredicate: (day) =>
        classroomFutureMinutes(day, DateTime.now()).isNotEmpty,
  );
  if (day == null || !context.mounted) return null;
  return showDialog<DateTime>(
    context: context,
    builder: (_) =>
        _FutureTimeDialog(day: day, initial: initial, chinese: chinese),
  );
}

class _FutureTimeDialog extends StatefulWidget {
  const _FutureTimeDialog({
    required this.day,
    required this.initial,
    required this.chinese,
  });
  final DateTime day;
  final DateTime? initial;
  final bool chinese;

  @override
  State<_FutureTimeDialog> createState() => _FutureTimeDialogState();
}

class _FutureTimeDialogState extends State<_FutureTimeDialog> {
  int? _hour;
  int? _minute;
  bool _expired = false;

  @override
  Widget build(BuildContext context) {
    final zh = widget.chinese;
    final valid = classroomFutureMinutes(widget.day, DateTime.now());
    final hours = valid.map((value) => value.hour).toSet().toList();
    final initial = widget.initial?.toLocal();
    final hour = hours.contains(_hour)
        ? _hour
        : hours.contains(initial?.hour)
        ? initial!.hour
        : hours.firstOrNull;
    final minutes = valid
        .where((v) => v.hour == hour)
        .map((v) => v.minute)
        .toList();
    final minute = minutes.contains(_minute)
        ? _minute
        : minutes.contains(initial?.minute)
        ? initial!.minute
        : minutes.firstOrNull;
    final selected = hour == null || minute == null
        ? null
        : DateTime(
            widget.day.year,
            widget.day.month,
            widget.day.day,
            hour,
            minute,
          );
    return AlertDialog(
      scrollable: true,
      title: Text(zh ? '选择截止时间' : 'Select due time'),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(MaterialLocalizations.of(context).formatFullDate(widget.day)),
            const SizedBox(height: 12),
            if (selected != null)
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 110,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: zh ? '小时 (24h)' : 'Hour (24h)',
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const ValueKey('classroom-due-hour'),
                          isExpanded: true,
                          value: hour,
                          items: [
                            for (final h in hours)
                              DropdownMenuItem(
                                value: h,
                                child: Text(h.toString().padLeft(2, '0')),
                              ),
                          ],
                          onChanged: (value) => setState(() {
                            _hour = value;
                            _minute = null;
                            _expired = false;
                          }),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 100,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: zh ? '分钟' : 'Minute',
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const ValueKey('classroom-due-minute'),
                          isExpanded: true,
                          value: minute,
                          items: [
                            for (final m in minutes)
                              DropdownMenuItem(
                                value: m,
                                child: Text(m.toString().padLeft(2, '0')),
                              ),
                          ],
                          onChanged: (value) => setState(() {
                            _hour = hour;
                            _minute = value;
                            _expired = false;
                          }),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            Text(
              selected == null || _expired
                  ? (zh
                        ? '时间已过，请重新选择未来时间。'
                        : 'Time has passed. Select a future time.')
                  : (zh
                        ? '仅可选择未来时间（本地时区）。'
                        : 'Only future times are available (local time).'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(zh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          key: const ValueKey('classroom-due-confirm'),
          onPressed: selected == null
              ? null
              : () {
                  if (!selected.isAfter(DateTime.now())) {
                    setState(() => _expired = true);
                    return;
                  }
                  Navigator.pop(context, selected);
                },
          child: Text(zh ? '确认时间' : 'Confirm time'),
        ),
      ],
    );
  }
}
