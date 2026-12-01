import assert from 'node:assert/strict';
import test from 'node:test';
import { createLiveKitProvider } from '../providers/livekit.ts';
import { LiveInteractionDirectory } from '../live/live-interactions.ts';
import type { RoomAttendee } from '../types.ts';

test('LiveKit cohost grant and revoke use the authoritative room service', async () => {
  const provider = createLiveKitProvider({
    env: {LIVEKIT_URL: 'ws://localhost:7880', LIVEKIT_API_KEY: 'test', LIVEKIT_API_SECRET: 'secret'},
    contractVersion: 1,
    normalizeDisplayName: value => String(value ?? '').trim(),
  });
  const { entry } = await provider.createRoom({roomCode: 'liveGrant', role: 'host'});
  entry.roomMode = 'broadcast';
  const now = new Date().toISOString();
  const host: RoomAttendee = {attendeeId: 'host', userId: 'host', externalUserId: 'host', joinedAt: now, role: 'host'};
  const viewer: RoomAttendee = {attendeeId: 'viewer', userId: 'viewer', externalUserId: 'viewer', joinedAt: now, role: 'viewer'};
  entry.attendees = [host, viewer];
  const directory = new LiveInteractionDirectory();
  directory.requestCohost(entry, viewer);
  assert.throws(() => directory.cohostTarget(entry, viewer, 'viewer', 'approve'), /Host permission/);
  const originalFetch = globalThis.fetch;
  const requests: Array<{url: string; body: Record<string, unknown>}> = [];
  globalThis.fetch = async (input, init) => {
    requests.push({url: String(input), body: JSON.parse(String(init?.body))});
    return new Response('{}', {status: 200});
  };
  try {
    const target = directory.cohostTarget(entry, host, 'viewer', 'approve');
    await provider.setLivePublishPermission!(entry, target.attendeeId, true);
    assert.equal(target.role, 'viewer');
    directory.respondCohost(entry, host, 'viewer', 'approve');
    assert.equal(target.role, 'participant');
    await provider.setLivePublishPermission!(entry, target.attendeeId, false);
    directory.respondCohost(entry, host, 'viewer', 'end');
    assert.equal(target.role, 'viewer');
    assert.equal(requests.length, 2);
    assert.match(requests[0]!.url, /UpdateParticipant$/);
    assert.deepEqual(requests[0]!.body.permission, {canSubscribe: true, canPublish: true, canPublishData: true});
    assert.deepEqual(requests[1]!.body.permission, {canSubscribe: true, canPublish: false, canPublishData: true});
    globalThis.fetch = async () => new Response('{"code":"not_found"}', {status: 404});
    await provider.setLivePublishPermission!(entry, viewer.attendeeId, false);
    await assert.rejects(provider.setLivePublishPermission!(entry, viewer.attendeeId, true));
  } finally {
    globalThis.fetch = originalFetch;
  }
});
