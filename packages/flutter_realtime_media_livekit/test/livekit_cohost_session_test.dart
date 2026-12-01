import 'package:flutter_realtime_media_core/flutter_realtime_media_core.dart';
import 'package:flutter_realtime_media_livekit/flutter_realtime_media_livekit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

LiveKitJoinInfo credentials(MediaRole role, {bool dynamic = true}) =>
    LiveKitJoinInfo(
      roomCode: 'live',
      participantId: 'local',
      identity: 'local',
      url: 'wss://example.invalid',
      token: 'fake',
      role: role,
      dynamicLivePermissions: dynamic,
    );

class _Room extends lk.Room {
  final local = _Local();
  int connects = 0;
  int disconnects = 0;
  @override
  lk.LocalParticipant get localParticipant => local;
  @override
  Future<void> connect(
    String url,
    String token, {
    lk.ConnectOptions? connectOptions,
    lk.RoomOptions? roomOptions,
    lk.FastConnectOptions? fastConnectOptions,
  }) async {
    connects++;
  }

  @override
  Future<void> disconnect() async {
    disconnects++;
  }
}

class _Local extends Fake implements lk.LocalParticipant {
  bool publish = false;
  @override
  String get identity => 'local';
  @override
  String get name => 'Local';
  @override
  DateTime get joinedAt => DateTime.utc(2026);
  @override
  bool get isSpeaking => false;
  @override
  bool isCameraEnabled() => false;
  @override
  lk.ParticipantPermissions get permissions => lk.ParticipantPermissions(
    canPublish: publish,
    canSubscribe: true,
    canPublishData: true,
  );
  @override
  lk.LocalTrackPublication? getTrackPublicationBySource(
    lk.TrackSource source,
  ) => null;
  @override
  Future<bool> dispose() async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'opt-in LiveKit cohost waits for grant and reuses one connection',
    () async {
      final provider = _Room();
      final factory = LiveKitSessionFactory(roomFactory: () => provider);
      final info = credentials(MediaRole.viewer);
      final session = factory.createSession(info);
      final switchable = session as MediaRoleSwitchable;
      await session.join(info);
      addTearDown(session.dispose);
      expect(session.capabilities.canPublishAudio, isFalse);
      switchable.setRoleChangeCallback((target) async {
        Future<void>.delayed(const Duration(milliseconds: 100), () {
          provider.local.publish = target.canPublishMedia;
        });
        return credentials(target);
      });
      final upgrade = switchable.switchRole(MediaRole.participant);
      expect(session.capabilities.canPublishAudio, isFalse);
      expect(identical(await upgrade, session), isTrue);
      expect(session.role, MediaRole.participant);
      expect(session.capabilities.canPublishAudio, isTrue);
      expect(session.snapshot.localMuted, isTrue);
      expect(session.snapshot.localVideoEnabled, isFalse);
      expect(
        identical(await switchable.switchRole(MediaRole.viewer), session),
        isTrue,
      );
      expect(session.role, MediaRole.viewer);
      expect(session.capabilities.canPublishAudio, isFalse);
      expect(provider.connects, 1);
      expect(provider.disconnects, 0);
    },
  );
  test(
    'legacy viewer retains subscribe-only interface and reconnect path',
    () async {
      final factory = LiveKitSessionFactory();
      final session = factory.createSession(
        credentials(MediaRole.viewer, dynamic: false),
      );
      expect(session, isA<BroadcastViewerSession>());
      expect(session, isNot(isA<InteractiveMediaSession>()));
      expect(factory.supportsRoleReconnect, isTrue);
      await session.dispose();
    },
  );
}
