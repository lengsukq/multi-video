import 'package:flutter_realtime_classroom_preset/flutter_realtime_classroom_preset.dart';
import 'package:flutter_realtime_sdk_runtime/flutter_realtime_sdk_runtime.dart';

/// An optional room-scoped teaching capability, independent of media room mode.
/// Reuses the existing classroom session when present: a room never polls twice.
class TeachingPreset extends RealtimeFeaturePlugin<ClassroomSession> {
  const TeachingPreset({
    this.repositoryFactory,
    this.pollInterval = const Duration(seconds: 2),
    this.enableForDirectRooms = false,
  });

  final ClassroomRepositoryFactory? repositoryFactory;
  final Duration pollInterval;
  final bool enableForDirectRooms;
  static const featureKey = RealtimeFeatureKey<ClassroomSession>('teaching');

  @override
  RealtimeFeatureKey<ClassroomSession> get key => featureKey;
  @override
  List<RealtimeFeatureKey<Object>> get optionalFeatures => [
    ClassroomPreset.featureKey,
  ];

  @override
  ClassroomSession? attach(RealtimeFeatureContext context) {
    // Existing classroom session retains its original lifecycle and wire protocol.
    if (context.feature(ClassroomPreset.featureKey) != null) return null;
    final media = context.media;
    final mode = media.backendMetadata['roomMode'];
    final factory = repositoryFactory;
    if (mode != 'meeting' &&
        mode != 'broadcast' &&
        !(enableForDirectRooms && factory != null)) {
      return null;
    }
    final url = context.backendUrl;
    final credential = media.participantCredential;
    if (factory == null && (url == null || credential == null)) return null;
    final chat = context.chat;
    final transport =
        chat is ChatSystemMessaging && chat!.capabilities.canSendMessage
        ? ChatInteractionRevisionTransport(
            chat as ChatSystemMessaging,
            roomCode: media.roomCode,
            eventType: 'teaching.state.changed',
          )
        : MediaInteractionRevisionTransport.forRoom(
            media,
            roomCode: media.roomCode,
            eventType: 'teaching.state.changed',
            topic: 'teaching.v1',
          );
    return ClassroomSession(
      factory?.call(context) ??
          HttpClassroomRepository(
            backendUrl: url!,
            roomCode: media.roomCode,
            participantId: media.participantId,
            participantCredential: credential!,
            roomOwnerCredential: media.roomOwnerCredential,
            tokenProvider: context.tokenProvider,
            requestTimeout:
                context.requestTimeout ?? const Duration(seconds: 10),
            useTeachingEndpoint: true,
          ),
      pollInterval: pollInterval,
      revisionTransport: _RevisionHints(transport),
    );
  }

  @override
  Future<void> start(ClassroomSession feature) => feature.start();

  @override
  Future<void> detach(ClassroomSession feature) => feature.dispose();
}

extension RealtimeRoomTeachingExtension on RealtimeRoom {
  /// A single session whether attached by the legacy or the new preset.
  TeachingToolSession? get teachingTools => teachingSession;

  /// Compatibility adapter for existing classroom event and record widgets.
  ClassroomSession? get teachingSession =>
      classroom ?? features.get(TeachingPreset.featureKey);
}

class _RevisionHints implements ClassroomRevisionTransport {
  const _RevisionHints(this.transport);
  final InteractionRevisionTransport transport;
  @override
  Stream<int> get revisions => transport.revisions;
  @override
  Future<void> publish(int revision) => transport.publish(revision);
  @override
  Future<void> dispose() => transport.dispose();
}
