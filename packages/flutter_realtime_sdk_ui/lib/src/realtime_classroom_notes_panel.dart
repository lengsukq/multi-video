import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_realtime_classroom_preset/flutter_realtime_classroom_preset.dart';
import 'package:flutter_realtime_media_ui/flutter_realtime_media_ui.dart';

import 'room_ui_controller.dart';
import 'classroom_sidebar_visuals.dart';

/// This export contains only authoritative notes, Q&A and class activities.
/// It is not an AI summary and its offsets are relative to room creation.
String buildClassroomLessonMinutes(
  ClassroomState state, {
  bool chinese = true,
  bool publicOnly = false,
}) {
  final notes = (state.notes ?? <ClassroomNote>[])
      .where((note) => !note.isMinutes && (!publicOnly || note.isPublic))
      .toList();
  final lines = <String>[
    '# ${chinese ? '课堂纪要' : 'Lesson minutes'} – ${state.roomCode}',
    '',
    chinese
        ? '> 根据当前课堂真实记录生成。时间点从房间创建开始，不代表录制播放进度。'
        : '> Derived from actual classroom records. Offsets are from room creation, not the recording timeline.',
    '',
    '## ${chinese ? '笔记与章节' : 'Notes and chapters'}',
  ];
  for (final note in notes) {
    final min = note.elapsedSeconds ~/ 60;
    final sec = (note.elapsedSeconds % 60).toString().padLeft(2, '0');
    final kind = note.kind == ClassroomNoteKind.chapter
        ? (chinese ? '章节' : 'Chapter')
        : (chinese ? '笔记' : 'Note');
    lines.add('- [$min:$sec] $kind: ${note.text}');
  }
  if (notes.isEmpty) {
    lines.add(chinese ? '- 暂无记录' : '- No notes recorded');
  }
  lines.addAll(['', '## ${chinese ? '课堂问答' : 'Questions'}']);
  for (final question in state.questions) {
    lines.add('- ${question.displayName}: ${question.text}');
    if (question.answer case final answer? when answer.isNotEmpty) {
      lines.add('  - ${chinese ? '回答' : 'Answer'}: $answer');
    }
  }
  if (state.questions.isEmpty) {
    lines.add(chinese ? '- 暂无问答' : '- No questions');
  }
  lines.addAll(['', '## ${chinese ? '课堂活动' : 'Activities'}']);
  for (final activity in state.tools?.activities ?? <ClassroomActivity>[]) {
    lines.add(
      '- ${activity.title} (${activity.kind.name}) – '
      '${activity.responseCount} ${chinese ? '人作答' : 'responses'}',
    );
  }
  if (state.tools?.activities.isEmpty ?? true) {
    lines.add(chinese ? '- 暂无活动' : '- No activities');
  }
  return lines.join('\n');
}

/// Teacher-managed notes and a read-only student timeline with real persistence.
/// The feature is absent for legacy classroom services.
class RealtimeClassroomNotesPanel extends StatefulWidget {
  const RealtimeClassroomNotesPanel({super.key});

  @override
  State<RealtimeClassroomNotesPanel> createState() =>
      _RealtimeClassroomNotesPanelState();
}

class _RealtimeClassroomNotesPanelState
    extends State<RealtimeClassroomNotesPanel> {
  final _composer = TextEditingController();
  bool _chapter = false;
  bool _public = true;
  bool _saving = false;

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _publishMinutes(
    ClassroomState state,
    RealtimeRoomUiController controller,
    bool zh,
  ) async {
    final minutes = buildClassroomLessonMinutes(
      state,
      chinese: zh,
      publicOnly: true,
    );
    if (minutes.length > 20000) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            zh
                ? '纪要超过 20000 字，请精简课堂记录后再发布。'
                : 'Minutes exceed 20,000 characters.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(zh ? '发布课堂纪要' : 'Publish lesson minutes'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(child: SelectableText(minutes)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(zh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(zh ? '公开给学生' : 'Publish to students'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await controller.publishClassroomMinutes(minutes);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save(RealtimeRoomUiController controller) async {
    final text = _composer.text.trim();
    if (text.isEmpty || text.length > (_chapter ? 140 : 2000) || _saving) {
      return;
    }
    setState(() => _saving = true);
    try {
      await controller.addClassroomNote(
        text,
        chapter: _chapter,
        isPublic: _public,
      );
      if (mounted) _composer.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(
    BuildContext context,
    ClassroomNote note,
    RealtimeRoomUiController controller,
  ) async {
    var edited = note.text;
    final changed = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(RealtimeStrings.of(dialog).isZh ? '编辑记录' : 'Edit note'),
        content: TextFormField(
          initialValue: note.text,
          onChanged: (value) => edited = value,
          maxLines: 4,
          maxLength: note.kind == ClassroomNoteKind.chapter
              ? 140
              : note.isMinutes
              ? 20000
              : 2000,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(RealtimeStrings.of(dialog).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, edited.trim()),
            child: Text(RealtimeStrings.of(dialog).isZh ? '保存' : 'Save'),
          ),
        ],
      ),
    );
    if (changed != null && changed.isNotEmpty && changed != note.text) {
      try {
        await controller.updateClassroomNote(note.id, changed);
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(SnackBar(content: Text(error.toString())));
        }
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
  }

  Future<void> _delete(
    BuildContext context,
    ClassroomNote note,
    RealtimeRoomUiController controller,
  ) async {
    final zh = RealtimeStrings.of(context).isZh;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(zh ? '删除这条记录？' : 'Delete this note?'),
        content: Text(zh ? '删除后不能恢复。' : 'This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(zh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(zh ? '删除' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await controller.deleteClassroomNote(note.id);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changeVisibility(
    BuildContext context,
    ClassroomNote note,
    RealtimeRoomUiController controller,
  ) async {
    final zh = RealtimeStrings.of(context).isZh;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          note.isPublic
              ? (zh ? '撤回公开记录？' : 'Withdraw shared record?')
              : (zh ? '向所有学生公开？' : 'Share with all students?'),
        ),
        content: Text(
          note.isPublic
              ? (zh
                    ? '撤回后学生将无法继续查看该记录。'
                    : 'Students will no longer see this record.')
              : (zh
                    ? '学生将能查看和复制这条记录。'
                    : 'Students will be able to read and copy this record.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(zh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(zh ? '确认' : 'Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await controller.updateClassroomNote(
        note.id,
        note.text,
        isPublic: !note.isPublic,
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = RealtimeRoomUiScope.of(context);
    final strings = RealtimeStrings.of(context);
    final zh = strings.isZh;
    final style = RealtimeStyle.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.classroomState;
        if (state?.notes == null) {
          return Center(
            child: Text(zh ? '课堂笔记服务不可用' : 'Notes service is unavailable'),
          );
        }
        final notes = state!.isTeacher
            ? state.notes!
            : state.notes!.where((note) => note.isPublic).toList();
        final canManage = controller.canManageClassroomNotes;
        final file = state.notesPersistence == 'file';
        // The entire workspace scrolls, including the composer. A fixed
        // composer + Expanded list overflowed short desktop sidebars.
        return ListView(
          children: [
            if (canManage)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: ClassroomSidebarCard(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClassroomSidebarSectionTitle(
                        title: zh ? '课堂记录' : 'Lesson notes',
                        icon: Icons.edit_note_rounded,
                        trailing: ClassroomSidebarStatus(
                          label: file
                              ? (zh ? '文件存储' : 'Server file')
                              : (zh ? '会话临时' : 'Session only'),
                          icon: file
                              ? Icons.cloud_done_outlined
                              : Icons.info_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        file
                            ? (zh
                                  ? '服务端文件保存；关房前请导出纪要。'
                                  : 'Stored on server disk. Export before closing the room.')
                            : (zh
                                  ? '当前仅会话内保存；关房或重启会丢失。'
                                  : 'Session-only storage. Closing or restarting removes notes.'),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: style.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          ChoiceChip(
                            avatar: const Icon(Icons.groups_outlined, size: 16),
                            label: Text(zh ? '公开给学生' : 'Shared with students'),
                            selected: _public,
                            onSelected: _saving
                                ? null
                                : (_) => setState(() => _public = true),
                          ),
                          ChoiceChip(
                            avatar: const Icon(Icons.lock_outline, size: 16),
                            label: Text(zh ? '仅教师' : 'Teacher only'),
                            selected: !_public,
                            onSelected: _saving
                                ? null
                                : (_) => setState(() => _public = false),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const ValueKey('classroom-note-compose'),
                        controller: _composer,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: _chapter ? 140 : 2000,
                        decoration: InputDecoration(
                          hintText: _chapter
                              ? (zh ? '输入章节标题' : 'Chapter title')
                              : (zh ? '记录教学重点、学生待办…' : 'Lesson highlights…'),
                          filled: true,
                          fillColor: style.surface,
                          border: OutlineInputBorder(
                            borderSide: BorderSide(color: style.border),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          isDense: true,
                        ),
                      ),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ChoiceChip(
                            label: Text(zh ? '笔记' : 'Note'),
                            selected: !_chapter,
                            onSelected: (_) => setState(() => _chapter = false),
                          ),
                          ChoiceChip(
                            label: Text(zh ? '章节标记' : 'Chapter'),
                            selected: _chapter,
                            onSelected: (_) => setState(() => _chapter = true),
                          ),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _composer,
                            builder: (context, value, _) {
                              final text = value.text.trim();
                              final valid =
                                  text.isNotEmpty &&
                                  text.length <= (_chapter ? 140 : 2000);
                              return FilledButton(
                                key: const ValueKey('classroom-note-save'),
                                onPressed: _saving || !valid
                                    ? null
                                    : () => _save(controller),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(75, 38),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: Text(
                                  _saving
                                      ? (zh ? '保存中' : 'Saving')
                                      : _public
                                      ? (zh ? '发布' : 'Publish')
                                      : (zh ? '保存' : 'Save'),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const ValueKey('classroom-minutes-copy'),
                          icon: const Icon(Icons.copy_all_outlined, size: 17),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text: buildClassroomLessonMinutes(
                                  state,
                                  chinese: zh,
                                ),
                              ),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    zh
                                        ? '课堂纪要已复制，请在关房前保存。'
                                        : 'Lesson minutes copied. Save them before leaving.',
                                  ),
                                ),
                              );
                            }
                          },
                          label: Text(zh ? '复制课堂纪要' : 'Copy lesson minutes'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const ValueKey('classroom-minutes-publish'),
                          icon: const Icon(Icons.campaign_outlined, size: 17),
                          onPressed: _saving
                              ? null
                              : () => _publishMinutes(state, controller, zh),
                          label: Text(
                            zh ? '发布公开课堂纪要' : 'Publish shared minutes',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (!canManage)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  zh
                      ? '老师发布的课堂笔记、章节与纪要将在这里实时更新。'
                      : 'Published notes, chapters and minutes appear here in real time.',
                  style: TextStyle(fontSize: 12, color: style.textMuted),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
              child: ClassroomSidebarSectionTitle(
                title: zh ? '课堂时间线' : 'Lesson timeline',
                icon: Icons.timeline_rounded,
                trailing: ClassroomSidebarStatus(label: '${notes.length}'),
              ),
            ),
            if (notes.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bookmarks_outlined,
                        size: 30,
                        color: style.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        zh ? '暂无课堂记录' : 'No lesson notes yet',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: style.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...notes.map((note) {
                final min = note.elapsedSeconds ~/ 60;
                final sec = (note.elapsedSeconds % 60).toString().padLeft(
                  2,
                  '0',
                );
                final kind = note.isMinutes
                    ? (zh ? '纪要' : 'Minutes')
                    : note.kind == ClassroomNoteKind.chapter
                    ? (zh ? '章节' : 'Chapter')
                    : (zh ? '笔记' : 'Note');
                final visibility = !canManage
                    ? ''
                    : note.isPublic
                    ? (zh ? ' · 公开' : ' · Shared')
                    : (zh ? ' · 私有' : ' · Private');
                return Padding(
                  key: ValueKey('classroom-note-${note.id}'),
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: ClassroomSidebarCard(
                    padding: const EdgeInsets.all(11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              note.isMinutes
                                  ? Icons.description_outlined
                                  : note.kind == ClassroomNoteKind.chapter
                                  ? Icons.bookmark_outline
                                  : Icons.edit_note_outlined,
                              size: 17,
                              color: style.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '$min:$sec · $kind$visibility',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: style.textMuted,
                                ),
                              ),
                            ),
                            if (canManage) ...[
                              IconButton(
                                tooltip: note.isPublic
                                    ? (zh ? '撤回公开' : 'Make private')
                                    : (zh ? '公开记录' : 'Share note'),
                                iconSize: 17,
                                onPressed: _saving
                                    ? null
                                    : () => _changeVisibility(
                                        context,
                                        note,
                                        controller,
                                      ),
                                icon: Icon(
                                  note.isPublic
                                      ? Icons.lock_outline
                                      : Icons.public,
                                ),
                              ),
                              IconButton(
                                key: ValueKey('classroom-note-edit-${note.id}'),
                                tooltip: zh ? '编辑记录' : 'Edit note',
                                iconSize: 17,
                                onPressed: _saving
                                    ? null
                                    : () => _edit(context, note, controller),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                key: ValueKey(
                                  'classroom-note-delete-${note.id}',
                                ),
                                tooltip: zh ? '删除记录' : 'Delete note',
                                iconSize: 17,
                                onPressed: _saving
                                    ? null
                                    : () => _delete(context, note, controller),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ],
                        ),
                        SelectableText(
                          note.text,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: style.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }
}
