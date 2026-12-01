import assert from 'node:assert/strict';
import test from 'node:test';
import { createLiveKitProvider } from '../providers/livekit.ts';
import { createAgoraProvider } from '../providers/agora.ts';
import { createTrtcProvider } from '../providers/trtc.ts';
import { createArtcProvider } from '../providers/artc.ts';
import { LiveInteractionDirectory } from '../live/live-interactions.ts';

const context = {
  contractVersion: 1,
  normalizeDisplayName: (value: unknown) => String(value ?? '').trim(),
  env: {
    LIVEKIT_URL: 'wss://example.invalid',
    LIVEKIT_API_KEY: 'test-key',
    LIVEKIT_API_SECRET: 'test-secret',
    AGORA_APP_ID: '0123456789abcdef0123456789abcdef',
    AGORA_APP_CERTIFICATE: 'abcdef0123456789abcdef0123456789',
    TRTC_SDK_APP_ID: '1400000001',
    TRTC_SDK_SECRET_KEY: 'test-trtc-secret',
    ARTC_APP_ID: 'test-artc-app',
    ARTC_APP_KEY: 'test-artc-key',
  },
};

for (const provider of [
  createLiveKitProvider(context), createAgoraProvider(context),
  createTrtcProvider(context), createArtcProvider(context),
]) {
  test(`${provider.id}: credentials follow authorized co-host role without changing identity or room scene`, async () => {
    const { entry } = await provider.createRoom({ roomCode: 'cohostTest', role: 'host' });
    entry.roomMode = 'broadcast';
    await provider.joinRoom({ entry, rawName: 'Host', role: 'host' });
    const joined = await provider.joinRoom({ entry, rawName: 'Viewer', role: 'viewer' });
    const [host, viewer] = entry.attendees;
    host!.role = 'host';
    viewer!.role = 'viewer';
    const refresh = provider.refreshCredentials!;
    const directory = new LiveInteractionDirectory();
    const participantId = joined.participantId!;
    assert.equal(provider.supportsRole('participant', entry), true);
    await assert.rejects(refresh({ entry, participantId, role: 'participant' }));
    directory.requestCohost(entry, viewer!);
    directory.respondCohost(entry, host!, viewer!.externalUserId, 'approve');
    const promoted = await refresh({ entry, participantId, role: 'participant' });
    assert.equal(promoted.role, 'participant');
    assert.equal(promoted.participantId, participantId);
    assert.equal(promoted.roomCode, entry.roomCode);
    if (provider.id === 'trtc' || provider.id === 'artc') {
      const block = promoted[provider.id] as Record<string, unknown>;
      assert.equal(block.scene, 'live');
    }
    directory.respondCohost(entry, host!, viewer!.externalUserId, 'end');
    await assert.rejects(refresh({ entry, participantId, role: 'participant' }));
    const demoted = await refresh({ entry, participantId, role: 'viewer' });
    assert.equal(demoted.role, 'viewer');
    assert.equal(demoted.participantId, participantId);
    assert.equal(entry.attendees.length, 2);
  });
}
