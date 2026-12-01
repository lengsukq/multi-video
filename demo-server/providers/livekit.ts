import crypto from 'node:crypto';
import type {
  MediaRole,
  NamedRoomEntry,
  NormalizeName,
  ProviderAdapter,
  ProviderFactoryContext,
} from '../types.ts';
import { mediaCapabilityMatrix } from './provider-capabilities.ts';
import { ProviderOperationError } from './provider-registry.ts';

function base64Url(value: string): string {
  return Buffer.from(value).toString('base64url');
}

export function createLiveKitProvider({
  env = process.env,
  contractVersion,
  normalizeDisplayName,
}: ProviderFactoryContext & { normalizeDisplayName: NormalizeName }): ProviderAdapter {
  const url = env.LIVEKIT_URL?.trim() || null;
  const apiKey = env.LIVEKIT_API_KEY?.trim() || null;
  const apiSecret = env.LIVEKIT_API_SECRET?.trim() || null;
  const ttlSeconds = Number(env.LIVEKIT_TOKEN_TTL_SECONDS ?? 600);

  function signToken({
    identity,
    name,
    roomName,
    role,
    classroomMicrophoneAllowed,
  }: {
    identity: string;
    name: string;
    roomName: string;
    role: MediaRole;
    classroomMicrophoneAllowed?: boolean;
  }): string {
    if (!apiKey || !apiSecret) {
      throw new Error('LiveKit is not configured.');
    }
    const now = Math.floor(Date.now() / 1000);
    const header = { alg: 'HS256', typ: 'JWT' };
    const payload = {
      iss: apiKey,
      sub: identity,
      nbf: now - 5,
      exp: now + ttlSeconds,
      ...(name ? { name } : {}),
      video: {
        roomJoin: true,
        room: roomName,
        canSubscribe: true,
        canPublish: role !== 'viewer',
        canPublishData: true,
        ...(role !== 'viewer' && classroomMicrophoneAllowed === false
          ? { canPublishSources: ['camera', 'screen_share', 'screen_share_audio'] }
          : {}),
      },
    };
    const unsigned = `${base64Url(JSON.stringify(header))}.${base64Url(JSON.stringify(payload))}`;
    const signature = crypto.createHmac('sha256', apiSecret).update(unsigned).digest('base64url');
    return `${unsigned}.${signature}`;
  }

  function signRoomCreateToken(): string {
    if (!apiKey || !apiSecret) throw new Error('LiveKit is not configured.');
    const now = Math.floor(Date.now() / 1000);
    const header = { alg: 'HS256', typ: 'JWT' };
    const payload = {
      iss: apiKey,
      sub: 'demo-room-admin',
      nbf: now - 5,
      exp: now + Math.min(ttlSeconds, 300),
      video: { roomCreate: true },
    };
    const unsigned = `${base64Url(JSON.stringify(header))}.${base64Url(JSON.stringify(payload))}`;
    const signature = crypto.createHmac('sha256', apiSecret).update(unsigned).digest('base64url');
    return `${unsigned}.${signature}`;
  }

  function signRoomAdminToken(roomName: string): string {
    if (!apiKey || !apiSecret) throw new Error('LiveKit is not configured.');
    const now = Math.floor(Date.now() / 1000);
    const header = { alg: 'HS256', typ: 'JWT' };
    const payload = {
      iss: apiKey,
      sub: 'demo-room-admin',
      nbf: now - 5,
      exp: now + Math.min(ttlSeconds, 300),
      video: { roomAdmin: true, room: roomName },
    };
    const unsigned = `${base64Url(JSON.stringify(header))}.${base64Url(JSON.stringify(payload))}`;
    const signature = crypto.createHmac('sha256', apiSecret).update(unsigned).digest('base64url');
    return `${unsigned}.${signature}`;
  }

  function roomServiceUrl(method: string): string {
    if (!url) throw new Error('LiveKit is not configured.');
    const endpoint = new URL(url);
    if (endpoint.protocol === 'ws:') endpoint.protocol = 'http:';
    if (endpoint.protocol === 'wss:') endpoint.protocol = 'https:';
    endpoint.pathname = `/twirp/livekit.RoomService/${method}`;
    endpoint.search = '';
    endpoint.hash = '';
    return endpoint.toString();
  }

  return {
    id: 'livekit',
    displayName: 'LiveKit',
    label: 'LiveKit WebRTC',
    description: 'WebRTC 原生流集群',
    themeKey: 'livekit',
    capabilityMatrix: mediaCapabilityMatrix({
      meeting: 'supported',
      broadcastHost: 'supported',
      broadcastViewer: 'supported',
      microphone: {
        support: 'conditional',
        note: 'participant / host 可发布，viewer 仅订阅。',
      },
      camera: {
        support: 'conditional',
        note: 'participant / host 可发布，viewer 仅订阅。',
      },
      screenShare: {
        support: 'conditional',
        note: 'participant / host 支持；移动 Web 浏览器受 LiveKit SDK 限制。',
      },
      rtcDataSend: 'supported',
      rtcDataReceive: 'supported',
      web: 'supported',
      credentialRefresh: 'conditional',
      moderation: {
        support: 'supported',
        note: 'host 可移除远端成员。',
      },
      closeRoom: {
        support: 'supported',
        note: 'host 可关闭房间。',
      },
    }),
    configurationError: 'LiveKit is not configured. Set LIVEKIT_URL, LIVEKIT_API_KEY, and LIVEKIT_API_SECRET.',
    isConfigured: () => Boolean(url && apiKey && apiSecret),
    metadata: () => ({ url }),
    supportsRole: () => true,
    async createRoom({ roomCode, role }) {
      const entry: NamedRoomEntry = {
        provider: 'livekit',
        roomCode,
        providerRoomName: `media-${roomCode}`,
        createdAt: new Date().toISOString(),
        attendees: [],
        lastHeartbeatMs: Date.now(),
      };
      return {
        entry,
        response: { contractVersion, provider: 'livekit', role, roomCode },
      };
    },
    async moderateRemoveParticipant(entry, participantId) {
      const room = entry as NamedRoomEntry;
      const target = room.attendees.find(
        (attendee) => attendee.attendeeId === participantId,
      );
      if (!target) return false;
      const response = await fetch(roomServiceUrl('RemoveParticipant'), {
        method: 'POST',
        signal: AbortSignal.timeout(10_000),
        headers: {
          Authorization: `Bearer ${signRoomAdminToken(room.providerRoomName)}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          room: room.providerRoomName,
          identity: participantId,
        }),
      });
      if (!response.ok) {
        throw new Error(
          `LiveKit RemoveParticipant failed with HTTP ${response.status}.`,
        );
      }
      room.attendees = room.attendees.filter(
        (attendee) => attendee.attendeeId !== participantId,
      );
      return true;
    },
    async setClassroomMicrophonePermission(entry, participantId, allowed) {
      const room = entry as NamedRoomEntry;
      if (room.roomMode !== 'meeting') {
        throw new Error('Classroom microphone permissions require meeting mode.');
      }
      const response = await fetch(roomServiceUrl('UpdateParticipant'), {
        method: 'POST',
        signal: AbortSignal.timeout(10_000),
        headers: {
          Authorization: `Bearer ${signRoomAdminToken(room.providerRoomName)}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          room: room.providerRoomName,
          identity: participantId,
          permission: {
            canSubscribe: true,
            canPublish: true,
            canPublishData: true,
            canPublishSources: allowed
              ? ['CAMERA', 'MICROPHONE', 'SCREEN_SHARE', 'SCREEN_SHARE_AUDIO']
              : ['CAMERA', 'SCREEN_SHARE', 'SCREEN_SHARE_AUDIO'],
          },
        }),
      });
      // A disconnected old participant is already unable to publish. Never
      // suppress permission or service errors when it is still present.
      if (!allowed && response.status === 404) {
        const error = await response.json().catch(() => null) as {code?: string} | null;
        if (error?.code === 'not_found') return;
      }
      if (!response.ok) {
        throw new Error(
          `LiveKit UpdateParticipant failed with HTTP ${response.status}.`,
        );
      }
    },
    async setLivePublishPermission(entry, participantId, allowed) {
      const room = entry as NamedRoomEntry;
      if (room.roomMode !== 'broadcast') {
        throw new Error('Live publishing grants require broadcast mode.');
      }
      const response = await fetch(roomServiceUrl('UpdateParticipant'), {
        method: 'POST',
        signal: AbortSignal.timeout(10_000),
        headers: {
          Authorization: `Bearer ${signRoomAdminToken(room.providerRoomName)}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          room: room.providerRoomName,
          identity: participantId,
          permission: {
            canSubscribe: true,
            canPublish: allowed,
            canPublishData: true,
          },
        }),
      });
      if (!allowed && response.status === 404) {
        const error = await response.json().catch(() => null) as {code?: string} | null;
        if (error?.code === 'not_found') return;
      }
      if (!response.ok) {
        throw new ProviderOperationError(502, 'live-publish-permission-failed',
          'LiveKit could not update the participant publishing permission.');
      }
    },
    async refreshCredentials({ entry, participantId, role }) {
      const room = entry as NamedRoomEntry;
      const attendee = room.attendees.find(person => person.attendeeId === participantId);
      if (!attendee || attendee.role !== role) {
        throw new ProviderOperationError(403, 'forbidden', 'Participant role is not authorized.');
      }
      if (room.roomMode !== 'broadcast') {
        throw new ProviderOperationError(400, 'unsupported-role', 'LiveKit role refresh requires broadcast.');
      }
      return {
        contractVersion, provider: 'livekit', role, roomCode: room.roomCode,
        participantId, displayName: attendee.displayName ?? attendee.externalUserId,
        livekit: { url, identity: participantId, dynamicLivePermissions: true, token: signToken({
          identity: participantId, name: attendee.displayName ?? attendee.externalUserId,
          roomName: room.providerRoomName, role,
        }) },
      };
    },
    async joinRoom({ entry, rawName, role, classroomMicrophoneAllowed }) {
      const room = entry as NamedRoomEntry;
      const identity = `p-${crypto.randomUUID()}`;
      const displayName = normalizeDisplayName(rawName) || identity;
      room.attendees.push({ attendeeId: identity, externalUserId: displayName, joinedAt: new Date().toISOString() });
      room.lastHeartbeatMs = Date.now();
      return {
        contractVersion,
        provider: 'livekit',
        role,
        roomCode: room.roomCode,
        participantId: identity,
        displayName,
        livekit: { url, dynamicLivePermissions: room.roomMode === 'broadcast', token: signToken({
          identity, name: displayName, roomName: room.providerRoomName,
          role, classroomMicrophoneAllowed,
        }), identity },
      };
    },
    async closeRoom({ entry }) {
      const room = entry as NamedRoomEntry;
      const response = await fetch(roomServiceUrl('DeleteRoom'), {
        method: 'POST',
        signal: AbortSignal.timeout(10_000),
        headers: {
          Authorization: `Bearer ${signRoomCreateToken()}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ room: room.providerRoomName }),
      });
      // LiveKit automatically removes empty rooms. Since the Demo creates the
      // room lazily on the first RTC join, it might never have existed, or it
      // might already have disappeared by the time the sweep closes it.
      // Accept only LiveKit's structured not_found response: a generic 404
      // could instead indicate a broken RoomService endpoint configuration.
      if (response.status === 404) {
        const body = await response.json().catch(() => null) as { code?: string } | null;
        if (body?.code === 'not_found') return;
      }
      if (!response.ok) {
        throw new Error(`LiveKit DeleteRoom failed with HTTP ${response.status}.`);
      }
    },
    removeAttendee(entry, who) {
      const before = entry.attendees.length;
      entry.attendees = entry.attendees.filter(
        (attendee) => attendee.attendeeId !== String(who),
      );
      return {
        removed: entry.attendees.length !== before,
        closeWhenEmpty: false,
      };
    },
    summarizeRoom(entry, { host }) {
      const room = entry as NamedRoomEntry;
      return {
        provider: 'livekit', roomCode: room.roomCode, meetingId: room.providerRoomName,
        externalMeetingId: room.providerRoomName, mediaRegion: 'LiveKit', createdAt: room.createdAt,
        lastHeartbeat: new Date(room.lastHeartbeatMs ?? Date.now()).toISOString(),
        idleSec: Math.max(0, Math.round((Date.now() - (room.lastHeartbeatMs ?? Date.now())) / 1000)),
        attendeeCount: room.attendees.length, attendees: room.attendees, shareText: room.roomCode,
        shareLink: `multimedia://join?roomCode=${room.roomCode}&server=${host}`,
      };
    },
  };
}
