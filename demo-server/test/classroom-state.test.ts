import assert from 'node:assert/strict';
import test from 'node:test';
import { ClassroomStateDirectory } from '../classroom/classroom-state.ts';
import type { RoomEntry } from '../types.ts';

const entry: RoomEntry = {
  provider: 'livekit', roomCode: 'class123', roomMode: 'meeting',
  createdAt: new Date().toISOString(), lastHeartbeatMs: Date.now(),
  attendees: [
    { attendeeId: 't1', userId: 'teacher', displayName: 'Teacher',
      externalUserId: 'teacher', joinedAt: new Date().toISOString() },
    { attendeeId: 's1', userId: 'student', displayName: 'Student',
      externalUserId: 'student', joinedAt: new Date().toISOString() },
  ],
};
const teacher = entry.attendees[0]!;
const student = entry.attendees[1]!;

test('classroom supports hand raise, Q&A and speaker grants with role enforcement', () => {
  const room = new ClassroomStateDirectory();
  let s = room.act(entry, student, false, { action: 'hand.raise', eventId: 'student-a-01' });
  assert.equal(s.stats.handsRaised, 1);
  assert.equal(s.role, 'student');
  const revision = s.revision;
  s = room.act(entry, student, false, { action: 'hand.raise', eventId: 'student-a-01' });
  assert.equal(s.revision, revision);
  assert.throws(
    () => room.act(entry, student, false, { action: 'speak.grant', userId: 'student' }),
    /Teacher permission required/,
  );
  s = room.act(entry, teacher, true, { action: 'speak.grant', userId: 'student' });
  assert.equal(s.stats.handsRaised, 0);
  assert.equal(s.students.find(p => p.userId === 'student')?.canSpeak, true);
  s = room.act(entry, student, false, { action: 'question.ask', text: 'What is RTC?' });
  assert.equal(s.stats.pendingQuestions, 1);
  const qid = s.questions[0]!.id;
  assert.throws(() => room.act(entry, student, false,
    { action: 'question.resolve', questionId: qid }), /Teacher permission required/);
  s = room.act(entry, teacher, true,
    { action: 'question.answer', questionId: qid, text: 'Real time communication' });
  assert.equal(s.questions[0]?.status, 'answered');
  s = room.act(entry, teacher, true,
    { action: 'question.resolve', questionId: qid });
  assert.equal(s.questions[0]?.status, 'resolved');
  s = room.act(entry, teacher, true, { action: 'speak.revoke', userId: 'student' });
  assert.equal(s.students.find(p => p.userId === 'student')?.canSpeak, false);
});

test('teacher notes and chapter markers are authorized, timecoded and idempotent', () => {
  const directory = new ClassroomStateDirectory();
  const room: RoomEntry = {
    ...entry,
    createdAt: new Date(Date.now() - 75_000).toISOString(),
    attendees: entry.attendees.map(a => ({...a})),
  };
  const teacher = room.attendees[0]!;
  const student = room.attendees[1]!;
  assert.deepEqual(directory.snapshot(room, false, 'student').notes, []);
  assert.throws(() => directory.act(room, student, false, {
    action: 'note.add', text: 'student intrusion',
  }), /Teacher permission required/);
  let s = directory.act(room, teacher, true, {
    action: 'note.add', text: 'Quadratics practice', kind: 'chapter',
    eventId: 'chapter-idem-001',
  });
  assert.equal(s.notes!.length, 1);
  assert.equal(s.notes![0]?.kind, 'chapter');
  assert.deepEqual(directory.snapshot(room, false, 'student').notes, []);
  assert.ok(s.notes![0]!.elapsedSeconds >= 74);
  assert.ok(s.notes![0]!.elapsedSeconds <= 78);
  assert.equal(s.notesPersistence, 'session');
  s = directory.act(room, teacher, true, {
    action: 'note.add', text: 'Quadratics practice', kind: 'chapter',
    eventId: 'chapter-idem-001',
  });
  assert.equal(s.notes!.length, 1);
  assert.throws(() => directory.act(room, teacher, true, {
    action: 'note.add', text: 'Edited payload', kind: 'chapter',
    eventId: 'chapter-idem-001',
  }), /Reused eventId/);
  const id = s.notes![0]!.id;
  s = directory.act(room, teacher, true, {
    action: 'note.update', noteId: id, text: 'Factoring roots',
  });
  assert.equal(s.notes![0]!.text, 'Factoring roots');
  assert.throws(() => directory.act(room, student, false, {
    action: 'note.delete', noteId: id,
  }), /Teacher permission required/);
  assert.throws(() => directory.act(room, teacher, true, {
    action: 'note.add', text: 'x'.repeat(141), kind: 'chapter',
  }), /Chapter title too long/);
  assert.throws(() => directory.act(room, teacher, true, {
    action: 'note.add', text: 'x'.repeat(2001), kind: 'note',
  }), /1-2000 characters/);
  s = directory.act(room, teacher, true, {
    action: 'note.delete', noteId: id,
  });
  assert.deepEqual(s.notes, []);
});

test('public notes, chapters and minutes sync read-only; private notes never leak', () => {
  const directory = new ClassroomStateDirectory();
  const room: RoomEntry = { ...entry, attendees: entry.attendees.map(a => ({...a})) };
  const [teacher, student] = room.attendees;
  const act = (raw: Record<string, unknown>) => directory.act(room, teacher!, true, raw);
  act({ action: 'note.add', text: 'Private teaching reminder' });
  act({ action: 'note.add', text: 'Chapter one', kind: 'chapter', isPublic: 'true' });
  act({ action: 'note.add', text: 'Shared minutes', isPublic: true, isMinutes: true });
  let view = directory.snapshot(room, false, 'student');
  assert.deepEqual(view.notes!.map(n => n.text), ['Chapter one', 'Shared minutes']);
  assert.equal(view.notes![1]?.isMinutes, true);
  const id = view.notes![0]!.id;
  assert.throws(() => directory.act(room, student!, false, { action: 'note.update', noteId: id, text: 'Intrusion' }), /Teacher permission required/);
  assert.throws(() => act({ action: 'note.add', text: 'Private minutes', isMinutes: true }), /public note/);
  act({ action: 'note.update', noteId: id, text: 'Updated chapter', isPublic: 'true' });
  view = directory.snapshot(room, false, 'student');
  assert.equal(view.notes![0]?.text, 'Updated chapter');
  act({ action: 'note.update', noteId: id, text: 'Updated chapter', isPublic: 'false' });
  assert.deepEqual(directory.snapshot(room, false, 'student').notes!.map(n => n.text), ['Shared minutes']);
  assert.equal(directory.snapshot(room, true, 'teacher').notes!.length, 3);
});

test('raised hands form a stable first-requested FIFO queue', () => {
  const room: RoomEntry = {
    ...entry,
    attendees: entry.attendees.map(a => ({ ...a })),
  };
  const alice = { attendeeId: 'a3', userId: 'alice',
    displayName: 'Alice', externalUserId: 'alice',
    joinedAt: new Date().toISOString() };
  room.attendees.unshift(alice);
  const directory = new ClassroomStateDirectory();
  directory.act(room, room.attendees[2]!, false, { action: 'hand.raise' });
  let state = directory.act(room, alice, false, { action: 'hand.raise' });
  assert.deepEqual(state.students.filter(s => s.handRaised).map(s => s.userId),
    ['student', 'alice']);
  directory.act(room, room.attendees[2]!, false, { action: 'hand.lower' });
  state = directory.act(room, room.attendees[2]!, false, { action: 'hand.raise' });
  assert.deepEqual(state.students.filter(s => s.handRaised).map(s => s.userId),
    ['alice', 'student']);
  assert.equal(state.stats.handRaisesTotal, 3);
});

test('offline students remain visible while online and hand counts update', () => {
  const directory = new ClassroomStateDirectory();
  const room: RoomEntry = {
    ...entry,
    classroomTeacherUserId: 'teacher',
    attendees: entry.attendees.map(a => ({ ...a })),
  };
  directory.snapshot(room, true, 'teacher');
  const first = directory.act(room, room.attendees[1]!, false, {
    action: 'hand.raise',
  });
  assert.equal(first.stats.handsRaised, 1);
  const previousRevision = first.revision;
  room.attendees = [room.attendees[0]!];
  const afterLeaving = directory.snapshot(room, true, 'teacher');
  assert.equal(afterLeaving.stats.onlineCount, 1);
  assert.equal(afterLeaving.stats.handsRaised, 0);
  assert.ok(afterLeaving.revision > previousRevision);
  assert.equal(afterLeaving.students.find(s => s.userId === 'student')?.online, false);
  assert.equal(afterLeaving.students.find(s => s.userId === 'student')?.role, 'student');
  assert.equal(afterLeaving.students.find(s => s.userId === 'teacher')?.role, 'teacher');
});

test('idempotency keys cannot be reused for different payloads', () => {
  const directory = new ClassroomStateDirectory();
  directory.act(entry, student, false, {
    action: 'question.ask', text: 'Question one', eventId: 'question-event-1',
  });
  assert.throws(() => directory.act(entry, student, false, {
    action: 'question.ask', text: 'Different question', eventId: 'question-event-1',
  }), /Reused eventId/);
});

test('Q&A limits prevent repeated question floods without affecting role enforcement', () => {
  const directory = new ClassroomStateDirectory();
  for (const text of ['One', 'Two', 'Three']) {
    directory.act(entry, student, false, { action: 'question.ask', text });
  }
  assert.throws(() => directory.act(entry, student, false, {
    action: 'question.ask', text: 'Four',
  }), /Please wait before asking/);
  assert.throws(() => directory.act(entry, student, false, {
    action: 'question.resolve', questionId: 'missing',
  }), /Teacher permission required/);
});

test('classroom only applies to meeting rooms and trims invalid actions', () => {
  const directory = new ClassroomStateDirectory();
  assert.throws(() => directory.act(entry, student, false,
    { action: 'question.ask', text: '' }), /Question must contain/);
  assert.throws(() => directory.act(entry, student, false,
    { action: 'unknown' }), /Unknown classroom action/);
  const live = { ...entry, roomMode: 'broadcast' as const };
  assert.throws(() => directory.snapshot(live, false), /Classroom requires a meeting/);
});

test('new participant identities reset grants and hands; unchanged identities keep grants', () => {
  const room:RoomEntry={...entry, attendees:entry.attendees.map(a=>({...a}))};
  const directory=new ClassroomStateDirectory();
  directory.snapshot(room,true);
  directory.act(room,room.attendees[0]!,true,{action:'speak.grant',userId:'student'});
  directory.act(room,room.attendees[1]!,false,{action:'hand.raise'});
  assert.equal(directory.snapshot(room,true).students.find(s=>s.userId==='student')?.canSpeak,true);
  room.attendees[1]={...room.attendees[1]!,attendeeId:'new-student'};
  const changed=directory.snapshot(room,true).students.find(s=>s.userId==='student');
  assert.equal(changed?.canSpeak,false);assert.equal(changed?.handRaised,false);
});

test('heartbeat pruning retains the old RTC identity for revocation before rejoin', () => {
  const room:RoomEntry={...entry, attendees:entry.attendees.map(a=>({...a}))};
  const directory=new ClassroomStateDirectory();
  directory.snapshot(room,true);
  directory.act(room,room.attendees[0]!,true,{action:'speak.grant',userId:'student'});
  room.attendees=room.attendees.filter(a=>a.userId!=='student');
  directory.snapshot(room,true);
  assert.equal(directory.previousParticipantId(room,'student'),'s1');
  directory.resetParticipant(room,'s1');
  room.attendees.push({...student,attendeeId:'s-new'});
  assert.equal(directory.snapshot(room,true).students.find(s=>s.userId==='student')?.canSpeak,false);
});
