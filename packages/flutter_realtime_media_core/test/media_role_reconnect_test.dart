import 'package:flutter_realtime_media_core/flutter_realtime_media_core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_media_session.dart';

MediaJoinInfo _info(MediaRole role) => MediaJoinInfo(
  providerId: 'fake',
  roomCode: 'live',
  participantId: 'same-id',
  role: role,
  payload: const {},
);

class _Presence extends Fake implements MediaRoomPresence, MediaRoomManagement {
  int leaves = 0;
  @override
  Future<void> heartbeat(String roomCode, {String? participantId}) async {}
  @override
  Future<void> leave(String roomCode, {String? participantId}) async {
    leaves++;
  }
}

void main() {
  test(
    'role reconnect preserves logical identity, presence and subscriptions',
    () async {
      final viewer = FakeMediaSession(
        providerId: 'fake',
        role: MediaRole.viewer,
      );
      await viewer.join(_info(MediaRole.viewer));
      final backend = _Presence();
      final sessions = <FakeMediaSession>[viewer];
      final room = MediaRoomSession.attach(
        roomCode: 'live',
        participantId: 'same-id',
        session: viewer,
        presence: backend,
        management: backend,
        heartbeatInterval: Duration.zero,
        backendMetadata: const {'roomMode': 'broadcast'},
        roleReconnect: (role) async {
          final next = FakeMediaSession(providerId: 'fake', role: role);
          sessions.add(next);
          return MediaRoleConnection(next, _info(role));
        },
      );
      final states = <MediaSessionState>[];
      final events = <MediaEvent>[];
      final stateSub = room.states.listen(states.add);
      final eventSub = room.events.listen(events.add);
      expect(room.canSwitchRole, isTrue);
      await room.switchRole(MediaRole.participant);
      expect(room.role, MediaRole.participant);
      expect(room.participantId, 'same-id');
      expect(viewer.disposeCount, 1);
      expect(backend.leaves, 0);
      final cohost = sessions.last;
      cohost.emitRemoteParticipant(id: 'other');
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<MediaParticipantJoined>().length, 1);
      expect(states, contains(MediaSessionState.connected));
      expect(states, isNot(contains(MediaSessionState.ended)));
      await room.switchRole(MediaRole.viewer);
      expect(cohost.actions, containsAll(['muted:true', 'video:false']));
      expect(room.role, MediaRole.viewer);
      expect(backend.leaves, 0);
      await stateSub.cancel();
      await eventSub.cancel();
      await room.dispose();
      expect(backend.leaves, 1);
    },
  );

  test(
    'failed replacement can retry without leaving the logical room',
    () async {
      final viewer = FakeMediaSession(
        providerId: 'fake',
        role: MediaRole.viewer,
      );
      await viewer.join(_info(MediaRole.viewer));
      final backend = _Presence();
      var attempts = 0;
      final room = MediaRoomSession.attach(
        roomCode: 'live',
        participantId: 'same-id',
        session: viewer,
        presence: backend,
        management: backend,
        heartbeatInterval: Duration.zero,
        roleReconnect: (role) async {
          final next = FakeMediaSession(
            providerId: 'fake',
            role: role,
            joinError: attempts++ == 0
                ? const RealtimeException(
                    code: RealtimeErrorCode.providerError,
                    message: 'join failed',
                  )
                : null,
          );
          return MediaRoleConnection(next, _info(role));
        },
      );
      await expectLater(
        room.switchRole(MediaRole.participant),
        throwsA(isA<RealtimeException>()),
      );
      expect(room.role, MediaRole.viewer);
      expect(backend.leaves, 0);
      await room.switchRole(MediaRole.participant);
      expect(room.role, MediaRole.participant);
      expect(backend.leaves, 0);
      await room.dispose();
      expect(backend.leaves, 1);
    },
  );
}
