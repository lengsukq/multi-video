part of 'livekit_media_session.dart';

/// Opt-in broadcast connection whose server controls its publishing grant.
/// Publication commands remain guarded by the actual provider permission.
class LiveKitCohostSession extends LiveKitInteractiveSession
    implements
        BroadcastViewerSession,
        MediaRoleSwitchable,
        MediaRoleSwitchAvailability {
  LiveKitCohostSession({required super.role, super.roomFactory})
    : assert(role != MediaRole.host),
      super._cohost();

  MediaRoleChangeCallback? _changeRole;

  @override
  bool get supportsRoleSwitch =>
      _joinInfo?.dynamicLivePermissions == true && _changeRole != null;

  @override
  void setRoleChangeCallback(MediaRoleChangeCallback? callback) {
    _changeRole = callback;
  }

  // Revocation closes local publishing controls immediately, even before the
  // live interaction snapshot arrives. Promotion still requires approval.
  void _refreshPermissionGate() {
    final permissions = _room?.localParticipant?.permissions;
    if (permissions == null || _disposed) return;
    final effectiveRole = permissions.canPublish ? role : MediaRole.viewer;
    _capabilities = _capabilitiesWithDataPermission(
      _capabilitiesForRole(effectiveRole),
      permissions.canPublishData,
    );
    _mapper._refreshSnapshot();
  }

  @override
  Future<MediaSession> switchRole(MediaRole targetRole) async {
    _ensureActive();
    if (targetRole == role) return this;
    final callback = _changeRole;
    final current = _joinInfo;
    if (!supportsRoleSwitch ||
        callback == null ||
        current == null ||
        targetRole == MediaRole.host) {
      throw const RealtimeException(
        code: RealtimeErrorCode.unsupportedFeature,
        message: 'LiveKit dynamic live publishing permissions are unavailable.',
        providerId: LiveKitJoinInfo.providerIdValue,
      );
    }
    final next = await callback(targetRole);
    if (next is! LiveKitJoinInfo ||
        next.role != targetRole ||
        !next.dynamicLivePermissions ||
        next.identity != current.identity ||
        next.roomCode != current.roomCode ||
        next.url != current.url) {
      throw const RealtimeException(
        code: RealtimeErrorCode.invalidArgument,
        message:
            'LiveKit role credentials must preserve the active room and identity.',
        providerId: LiveKitJoinInfo.providerIdValue,
      );
    }
    final shouldPublish = targetRole.canPublishMedia;
    // UpdateParticipant and the provider's permission update arrive on
    // separate channels. Never open publishing controls before confirmation.
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (true) {
      _ensureActive();
      final permissions = _requireLocalParticipant().permissions;
      if (permissions.canSubscribe && permissions.canPublish == shouldPublish) {
        if (!shouldPublish) {
          await _detachProcessedVideoBeforeRoomTeardown();
        }
        _ensureActive();
        _role = targetRole;
        _joinInfo = next;
        _refreshPermissionGate();
        return this;
      }
      if (DateTime.now().isAfter(deadline)) {
        throw const RealtimeException(
          code: RealtimeErrorCode.providerError,
          message:
              'LiveKit has not confirmed the requested publishing permission.',
          providerId: LiveKitJoinInfo.providerIdValue,
          recoverable: true,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}
