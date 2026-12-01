import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_realtime_teaching_core/flutter_realtime_teaching_core.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';
import 'classroom_strings.dart';
import 'classroom_tool_command_builder.dart';

class ClassroomTimerCard extends StatefulWidget {
  const ClassroomTimerCard({
    super.key,
    required this.timer,
    required this.state,
    required this.classroom,
    this.onActionError,
  });
  final ClassroomTimer timer;
  final TeachingToolSnapshot state;
  final TeachingToolSession classroom;
  final ValueChanged<RealtimeException>? onActionError;

  @override
  State<ClassroomTimerCard> createState() => _ClassroomTimerCardState();
}

class _ClassroomTimerCardState extends State<ClassroomTimerCard> {
  Timer? _clock;
  @override
  void initState() {
    super.initState();
    _restartClock();
  }

  void _restartClock() {
    _clock?.cancel();
    if (widget.timer.remaining() == Duration.zero) return;
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (widget.timer.remaining() == Duration.zero) _clock?.cancel();
    });
  }

  @override
  void didUpdateWidget(covariant ClassroomTimerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timer.endsAt != widget.timer.endsAt) _restartClock();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timer = widget.timer;
    final state = widget.state;
    final classroom = widget.classroom;
    final onActionError = widget.onActionError;
    final s = ClassroomStrings.of(context);
    final style = RealtimeStyle.of(context);
    return ClassroomToolCommandBuilder(
      onActionError: onActionError,
      builder: (context, run, pending) {
        final remaining = timer.remaining();
        final isEnded = remaining <= Duration.zero;
        final totalSeconds = (remaining.inMilliseconds + 999) ~/ 1000;
        final minutes = totalSeconds ~/ 60;
        final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
        final formatted = '$minutes:$seconds';

        final accent = isEnded ? style.textMuted : style.primary;
        return RealtimeCard(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          radius: RealtimeUiTokens.cardRadius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_outlined, color: accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      timer.title,
                      style: TextStyle(
                        color: style.text,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  RealtimePill(
                    label: s.t(isEnded ? 'ended' : 'inProgress'),
                    foreground: isEnded ? style.textMuted : style.success,
                    background: isEnded
                        ? style.surfaceSubtle
                        : style.successSubtle,
                    borderColor: isEnded
                        ? style.border
                        : style.success.withValues(alpha: .25),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: style.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      s.t('remaining'),
                      style: TextStyle(fontSize: 12, color: style.textMuted),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatted,
                        style: TextStyle(
                          fontSize: 44,
                          height: 1.12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (state.canPublishTeachingTools) ...[
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (!isEnded)
                      OutlinedButton.icon(
                        onPressed: pending
                            ? null
                            : () => run(
                                () => classroom.extendTimer(
                                  const Duration(minutes: 1),
                                ),
                              ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(s.chinese ? '延长 1 分钟' : '+1 minute'),
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: style.danger,
                      ),
                      onPressed: pending
                          ? null
                          : () => run(classroom.stopTimer),
                      icon: const Icon(Icons.stop_circle_outlined, size: 18),
                      label: Text(s.t('stopTimer')),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
