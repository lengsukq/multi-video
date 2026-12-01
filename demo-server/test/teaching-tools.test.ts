import assert from 'node:assert/strict';
import test from 'node:test';
import { ClassroomStateDirectory } from '../classroom/classroom-state.ts';
import type { RoomEntry } from '../types.ts';

for (const roomMode of ['meeting', 'broadcast'] as const) {
  test(`teaching authority is isolated from media privileges in ${roomMode}`, () => {
    const now = new Date().toISOString();
    const host = { attendeeId: 'host-id', userId: 'host', externalUserId: 'host', role: 'host' as const, joinedAt: now };
    const member = { attendeeId: 'member-id', userId: 'member', externalUserId: 'member', role: 'participant' as const, joinedAt: now };
    const entry: RoomEntry = {
      roomCode: 'shared-tool-room', roomMode, provider: 'livekit',
      ...(roomMode === 'meeting' ? { meetingMode: 'standard' as const, classroomTeacherUserId: 'host' } : {}),
      createdAt: now, lastHeartbeatMs: Date.now(), attendees: [host, member],
    };
    const directory = new ClassroomStateDirectory();
    const publish = {
      action: 'tool.activity.publish',
      payload: JSON.stringify({ kind: 'quiz', title: '2+2?', options: ['3', '4'], correctOption: 1 }),
      eventId: 'teaching-publish-1',
    };
    assert.throws(() => directory.teachingAct(entry, member, false, publish), /Teacher permission/);
    const published = directory.teachingAct(entry, host, true, publish);
    const id = published.tools.activities[0]!.id;
    const received = directory.teachingSnapshot(entry, false, 'member');
    assert.equal(received.tools.activities[0]!.id, id);
    assert.equal(received.tools.activities[0]!.correctOption, undefined);
    const answer = directory.teachingAct(entry, member, false, {
      action: 'tool.activity.answer', payload: JSON.stringify({ activityId: id, option: 1 }),
    });
    assert.equal(answer.tools.activities[0]!.selfAnswer, 1);
    assert.equal(directory.teachingAct(entry, host, true, publish).tools.activities.length, 1);
    for (const action of ['speak.grant', 'hand.raise', 'tool.content.mode', 'tool.whiteboard.page.add']) {
      assert.throws(() => directory.teachingAct(entry, host, true, { action }), /Unsupported teaching action/);
    }
    assert.throws(() => directory.act(entry, host, true, publish), /Classroom requires|Teaching is disabled/);
    directory.teachingAct(entry, host, true, { action: 'note.add', text: 'Private note' });
    directory.teachingAct(entry, host, true, { action: 'note.add', text: 'Shared note', isPublic: 'true' });
    assert.deepEqual(directory.teachingSnapshot(entry, false, 'member').notes.map(note => note.text), ['Shared note']);
  });
}
