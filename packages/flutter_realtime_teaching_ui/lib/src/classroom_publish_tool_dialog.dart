import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart'
    show CupertinoTimerPicker, CupertinoTimerPickerMode;
import 'classroom_time_picker.dart';
import 'package:flutter_realtime_teaching_core/flutter_realtime_teaching_core.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';
import 'classroom_strings.dart';
import 'classroom_tool_kind.dart';
import 'teaching_tool_catalog.dart';

class ClassroomPublishToolDialog extends StatefulWidget {
  const ClassroomPublishToolDialog({
    required this.kind,
    required this.classroom,
    required this.strings,
    this.onActionError,
  });

  final ClassroomToolKind kind;
  final TeachingToolSession classroom;
  final ClassroomStrings strings;
  final ValueChanged<RealtimeException>? onActionError;

  @override
  State<ClassroomPublishToolDialog> createState() =>
      ClassroomPublishToolDialogState();
}

class ClassroomPublishToolDialogState
    extends State<ClassroomPublishToolDialog> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  Duration _duration = const Duration(minutes: 5);
  DateTime? _dueAt;
  int? _correct;
  var _options = <String>[];
  Object? _dialogError;
  var _publishing = false;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController();
    _body = TextEditingController();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  List<String> _extractOptions(String text) => text
      .split('\n')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  String _durationLabel(Duration value, bool zh) {
    final h = value.inHours;
    final m = value.inMinutes % 60;
    final s = value.inSeconds % 60;
    return [
      if (h > 0) '$h${zh ? ' 小时' : ' h'}',
      if (m > 0) '$m${zh ? ' 分钟' : ' min'}',
      if (s > 0 || value == Duration.zero) '$s${zh ? ' 秒' : ' sec'}',
    ].join(' ');
  }

  Future<void> _pickDuration(bool zh) async {
    var selected = _duration.inHours >= 24
        ? const Duration(hours: 23, minutes: 59, seconds: 59)
        : _duration;
    final result = await showDialog<Duration>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text(zh ? '设置倒计时时长' : 'Set countdown duration'),
          content: SizedBox(
            width: 320,
            height: 220,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 320,
                height: 216,
                child: CupertinoTimerPicker(
                  mode: CupertinoTimerPickerMode.hms,
                  initialTimerDuration: selected,
                  onTimerDurationChanged: (value) =>
                      update(() => selected = value),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(zh ? '取消' : 'Cancel'),
            ),
            FilledButton(
              onPressed: selected == Duration.zero
                  ? null
                  : () => Navigator.pop(context, selected),
              child: Text(zh ? '确定' : 'Confirm'),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      setState(() {
        _duration = result;
        _dialogError = null;
      });
    }
  }

  Future<void> _pickDue(bool zh) async {
    final result = await pickClassroomFutureDateTime(
      context,
      initial: _dueAt,
      chinese: zh,
    );
    if (mounted && result != null) {
      setState(() {
        _dueAt = result;
        _dialogError = null;
      });
    }
  }

  Future<void> _editOptions(bool zh) async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) =>
          _TeachingChoiceEditor(initialOptions: _options, chinese: zh),
    );
    if (!mounted || result == null) return;
    final text = result.join('\n');
    _body.text = text;
    _applyOptions(text);
  }

  void _applyOptions(String text) {
    setState(() {
      final selected = _correct != null && _correct! < _options.length
          ? _options[_correct!]
          : null;
      _options = _extractOptions(text);
      _correct =
          selected != null && _options.where((v) => v == selected).length == 1
          ? _options.indexOf(selected)
          : null;
      _dialogError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind.name;
    final strings = widget.strings;
    final activity = kind == 'quiz' || kind == 'poll';
    final single = kind == 'announcement' || kind == 'focus';
    final zh = Localizations.localeOf(context).languageCode == 'zh';

    final style = RealtimeStyle.of(context);

    return RealtimeGlassDialog(
      icon: widget.kind.icon,
      iconColor: widget.kind.accent(style.isDark),
      iconBackground: widget.kind.accent(style.isDark).withValues(alpha: .12),
      stickyActions: true,
      title: Text(strings.t(kind)),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.kind.description(zh),
              style: TextStyle(color: style.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _title,
              enabled: !_publishing,
              maxLength: single
                  ? 1000
                  : activity
                  ? 500
                  : 120,
              onChanged: (_) {
                if (_dialogError != null) setState(() => _dialogError = null);
              },
              maxLines: single
                  ? 3
                  : activity
                  ? 2
                  : 1,
              style: TextStyle(fontSize: 14, color: style.text),
              decoration: InputDecoration(
                labelText: single
                    ? strings.t('text')
                    : activity
                    ? (zh ? '问题' : 'Question')
                    : (zh ? '标题' : 'Title'),
                hintText: single
                    ? (zh ? '输入要发送的内容' : 'What would you like to share?')
                    : activity
                    ? (zh ? '输入互动问题' : 'Ask the room a question')
                    : null,
                filled: true,
                fillColor: style.surfaceSubtle,
                labelStyle: TextStyle(color: style.textMuted),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(
                    RealtimeUiTokens.controlRadius,
                  ),
                  borderSide: BorderSide(color: style.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(
                    RealtimeUiTokens.controlRadius,
                  ),
                  borderSide: BorderSide(color: style.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(
                    RealtimeUiTokens.controlRadius,
                  ),
                  borderSide: BorderSide(color: style.primary, width: 1.5),
                ),
              ),
            ),
            if (!single && kind != 'timer')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  controller: _body,
                  enabled: !_publishing,
                  maxLines: kind == 'materials'
                      ? 2
                      : activity
                      ? 5
                      : 3,
                  style: TextStyle(fontSize: 14, color: style.text),
                  keyboardType: kind == 'materials'
                      ? TextInputType.url
                      : TextInputType.multiline,
                  maxLength: kind == 'materials' ? 2048 : 2000,
                  onChanged: activity
                      ? _applyOptions
                      : (_) {
                          if (_dialogError != null) {
                            setState(() => _dialogError = null);
                          }
                        },
                  decoration: InputDecoration(
                    labelText: strings.t(
                      activity
                          ? 'options'
                          : kind == 'materials'
                          ? 'link'
                          : 'text',
                    ),
                    filled: true,
                    fillColor: style.surfaceSubtle,
                    labelStyle: TextStyle(color: style.textMuted),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        RealtimeUiTokens.controlRadius,
                      ),
                      borderSide: BorderSide(color: style.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        RealtimeUiTokens.controlRadius,
                      ),
                      borderSide: BorderSide(color: style.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(
                        RealtimeUiTokens.controlRadius,
                      ),
                      borderSide: BorderSide(color: style.primary, width: 1.5),
                    ),
                  ),
                ),
              ),
            if (activity) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  zh
                      ? '${_options.length}/8 个选项 · 每项最多 200 字'
                      : '${_options.length}/8 options · 200 characters each',
                  style: TextStyle(color: style.textMuted, fontSize: 12),
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _publishing ? null : () => _editOptions(zh),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: Text(zh ? '逐项编辑选项' : 'Edit choices individually'),
                ),
              ),
              if (kind == 'poll')
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final preset in [
                      (zh ? '是 / 否' : 'Yes / No', zh ? '是\n否' : 'Yes\nNo'),
                      (
                        zh ? '满意度' : 'Satisfaction',
                        zh
                            ? '非常满意\n满意\n一般\n不满意'
                            : 'Very satisfied\nSatisfied\nNeutral\nDissatisfied',
                      ),
                    ])
                      ActionChip(
                        label: Text(preset.$1),
                        onPressed: _publishing
                            ? null
                            : () {
                                _body.text = preset.$2;
                                _applyOptions(preset.$2);
                              },
                      ),
                  ],
                ),
              const SizedBox(height: 8),
            ],
            if (kind == 'timer') ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(zh ? '倒计时时长' : 'Countdown duration'),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final minutes in [1, 3, 5, 10, 15, 30, 60])
                    ChoiceChip(
                      key: ValueKey('classroom-duration-$minutes'),
                      label: Text(
                        _durationLabel(Duration(minutes: minutes), zh),
                      ),
                      selected: _duration == Duration(minutes: minutes),
                      onSelected: _publishing
                          ? null
                          : (_) => setState(() {
                              _duration = Duration(minutes: minutes);
                              _dialogError = null;
                            }),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('classroom-duration-custom'),
                onPressed: _publishing ? null : () => _pickDuration(zh),
                icon: const Icon(Icons.timer_outlined),
                label: Text(
                  '${zh ? '自定义' : 'Custom'} · ${_durationLabel(_duration, zh)}',
                ),
              ),
            ],
            if (kind == 'homework') ...[
              const SizedBox(height: 8),
              InputDecorator(
                decoration: InputDecoration(
                  labelText: zh ? '截止时间（选填）' : 'Due date & time (optional)',
                  border: const OutlineInputBorder(),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        key: const ValueKey('classroom-homework-due'),
                        onPressed: _publishing ? null : () => _pickDue(zh),
                        icon: const Icon(Icons.event_outlined),
                        label: Text(
                          _dueAt == null
                              ? (zh ? '选择日期和时间' : 'Choose date and time')
                              : classroomDateTimeLabel(context, _dueAt!),
                        ),
                      ),
                    ),
                    if (_dueAt != null)
                      IconButton(
                        tooltip: zh ? '清除截止时间' : 'Clear due time',
                        onPressed: _publishing
                            ? null
                            : () => setState(() {
                                _dueAt = null;
                                _dialogError = null;
                              }),
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                zh
                    ? '只允许未来时间，按本地时区显示。'
                    : 'Future times only, shown in your local time zone.',
                style: TextStyle(color: style.textMuted, fontSize: 12),
              ),
            ],
            if (kind == 'quiz')
              DropdownButtonFormField<int>(
                key: ValueKey((_options.join('\n'), _correct)),
                initialValue: _correct,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: strings.t('correct'),
                  labelStyle: TextStyle(color: style.textMuted),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      RealtimeUiTokens.controlRadius,
                    ),
                    borderSide: BorderSide(color: style.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      RealtimeUiTokens.controlRadius,
                    ),
                    borderSide: BorderSide(color: style.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      RealtimeUiTokens.controlRadius,
                    ),
                    borderSide: BorderSide(color: style.primary, width: 1.5),
                  ),
                ),
                items: List.generate(
                  _options.length,
                  (index) => DropdownMenuItem(
                    value: index,
                    child: Text(
                      '${index + 1}. ${_options[index]}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: style.text),
                    ),
                  ),
                ),
                onChanged: _publishing
                    ? null
                    : (value) => setState(() {
                        _correct = value;
                        _dialogError = null;
                      }),
              ),
            if (_publishing)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: LinearProgressIndicator(
                  color: style.text,
                  backgroundColor: style.primarySubtle,
                ),
              ),
            if (_dialogError != null)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: style.dangerSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: style.danger.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: style.danger,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '$_dialogError',
                        style: TextStyle(
                          color: style.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _publishing ? null : () => Navigator.of(context).pop(),
          child: Text(
            strings.t('cancel'),
            style: TextStyle(color: style.textMuted),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: style.primary,
            foregroundColor: style.onAccent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(
                RealtimeUiTokens.controlRadius,
              ),
            ),
          ),
          onPressed: _publishing
              ? null
              : () async {
                  final title = _title.text.trim();
                  final body = _body.text.trim();
                  final url = kind == 'materials' ? Uri.tryParse(body) : null;
                  final invalidInput = title.isEmpty
                      ? (zh ? '请输入标题或内容。' : 'Enter a title or content.')
                      : kind == 'homework' && body.isEmpty
                      ? (zh ? '请输入作业内容。' : 'Enter homework instructions.')
                      : kind == 'homework' &&
                            _dueAt != null &&
                            !_dueAt!.isAfter(DateTime.now())
                      ? (zh
                            ? '截止时间必须晚于当前时间。'
                            : 'Due time must be in the future.')
                      : kind == 'materials' &&
                            (url == null ||
                                !['http', 'https'].contains(url.scheme) ||
                                url.host.isEmpty ||
                                url.userInfo.isNotEmpty)
                      ? (zh
                            ? '请输入有效的 HTTP(S) 链接。'
                            : 'Enter a valid HTTP(S) link.')
                      : null;
                  if (invalidInput != null) {
                    setState(() => _dialogError = invalidInput);
                    return;
                  }
                  if (activity) {
                    _options = _extractOptions(_body.text);
                    final invalid = _options.length < 2 || _options.length > 8
                        ? (zh ? '请输入 2–8 个选项。' : 'Enter 2–8 options.')
                        : _options.any((option) => option.length > 200)
                        ? (zh
                              ? '每个选项最多 200 字。'
                              : 'Each option must be at most 200 characters.')
                        : _options.toSet().length != _options.length
                        ? (zh ? '选项不能重复。' : 'Options must be distinct.')
                        : kind == 'quiz' &&
                              (_correct == null || _correct! >= _options.length)
                        ? (zh
                              ? '请选择有效的正确答案。'
                              : 'Select a valid correct answer.')
                        : null;
                    if (invalid != null) {
                      setState(() => _dialogError = invalid);
                      return;
                    }
                  }
                  setState(() {
                    _publishing = true;
                    _dialogError = null;
                  });
                  try {
                    final session = widget.classroom;
                    switch (kind) {
                      case 'announcement':
                        await session.publishAnnouncement(_title.text.trim());
                      case 'focus':
                        await session.remindFocus(_title.text.trim());
                      case 'homework':
                        await session.publishHomework(
                          title: _title.text.trim(),
                          instructions: _body.text.trim(),
                          dueAt: _dueAt,
                        );
                      case 'materials':
                        await session.shareMaterial(
                          title: _title.text.trim(),
                          url: _body.text.trim(),
                        );
                      case 'timer':
                        await session.startTimer(
                          title: _title.text.trim(),
                          duration: _duration,
                        );
                      case 'quiz':
                      case 'poll':
                        await session.publishActivity(
                          kind: kind == 'quiz'
                              ? ClassroomActivityKind.quiz
                              : ClassroomActivityKind.poll,
                          title: _title.text.trim(),
                          options: _options,
                          correctOption: kind == 'quiz' ? _correct : null,
                        );
                    }
                    if (context.mounted) Navigator.of(context).pop();
                  } catch (error, stack) {
                    final failure = normalizeRealtimeException(
                      error,
                      domain: "classroom.ui.publish",
                      stackTrace: stack,
                    );
                    widget.onActionError?.call(failure);
                    if (context.mounted) {
                      setState(() {
                        _publishing = false;
                        _dialogError = failure;
                      });
                    }
                  }
                },
          child: Text(strings.t('publish')),
        ),
      ],
    );
  }
}

class _TeachingChoiceEditor extends StatefulWidget {
  const _TeachingChoiceEditor({
    required this.initialOptions,
    required this.chinese,
  });
  final List<String> initialOptions;
  final bool chinese;
  @override
  State<_TeachingChoiceEditor> createState() => _TeachingChoiceEditorState();
}

class _TeachingChoiceEditorState extends State<_TeachingChoiceEditor> {
  late final List<TextEditingController> _choices = [
    for (final option in widget.initialOptions.take(8))
      TextEditingController(text: option),
    for (var i = widget.initialOptions.length; i < 2; i++)
      TextEditingController(),
  ];
  @override
  void dispose() {
    for (final controller in _choices) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.chinese;
    return AlertDialog(
      title: Text(zh ? '编辑选项' : 'Edit choices'),
      scrollable: true,
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _choices.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: ObjectKey(_choices[i]),
                        controller: _choices[i],
                        maxLength: 200,
                        decoration: InputDecoration(
                          labelText: '${zh ? '选项' : 'Choice'} ${i + 1}',
                          counterText: '',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    if (_choices.length > 2)
                      IconButton(
                        tooltip: zh ? '删除选项' : 'Remove choice',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () {
                          final controller = _choices[i];
                          setState(() => _choices.removeAt(i));
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => controller.dispose(),
                          );
                        },
                      ),
                  ],
                ),
              ),
            if (_choices.length < 8)
              OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _choices.add(TextEditingController())),
                icon: const Icon(Icons.add_rounded),
                label: Text(zh ? '添加选项' : 'Add choice'),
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
          onPressed: () => Navigator.pop(
            context,
            _choices
                .map((c) => c.text.trim())
                .where((v) => v.isNotEmpty)
                .toList(),
          ),
          child: Text(zh ? '应用' : 'Apply'),
        ),
      ],
    );
  }
}
