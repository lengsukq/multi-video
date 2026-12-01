enum ClassroomToolAction {
  noticePublish('notice.publish'),
  homeworkPublish('homework.publish'),
  materialShare('material.share'),
  timerStart('timer.start'),
  timerExtend('timer.extend'),
  timerStop('timer.stop'),
  activityPublish('activity.publish'),
  activityAnswer('activity.answer'),
  activityClose('activity.close'),
  annotationSource('annotation.source'),
  annotationPresentation('annotation.presentation'),
  annotationBegin('annotation.begin'),
  annotationAppend('annotation.append'),
  annotationErase('annotation.erase'),
  annotationUndo('annotation.undo'),
  annotationClear('annotation.clear'),
  contentMode('content.mode');

  const ClassroomToolAction(this.wireName);
  final String wireName;
}
