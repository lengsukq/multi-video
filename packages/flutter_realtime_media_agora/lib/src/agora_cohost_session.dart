part of 'agora_media_session.dart';

/// Native live broadcasting connection with an authorized, confirmed role change.
class AgoraCohostSession extends AgoraInteractiveSession
    implements
        BroadcastViewerSession,
        MediaRoleSwitchable,
        MediaRoleSwitchAvailability {
  AgoraCohostSession(super.role, {super.engineFactory}) : super._cohost();

  MediaRoleChangeCallback? _changeRole;
  Completer<void>? _roleConfirmation;
  agora.ClientRoleType? _expectedRole;
  agora.ClientRoleType? _confirmedRole;

  @override
  bool get supportsRoleSwitch =>
      _joinInfo?.dynamicLiveRoles == true && _changeRole != null;

  @override
  void setRoleChangeCallback(MediaRoleChangeCallback? callback) {
    _changeRole = callback;
  }

  void _onRoleChanged(agora.ClientRoleType role) {
    _confirmedRole = role;
    final confirmation = _roleConfirmation;
    if (confirmation != null &&
        !confirmation.isCompleted &&
        role == _expectedRole) {
      confirmation.complete();
    }
  }

  void _onRoleChangeFailed(
    agora.ClientRoleChangeFailedReason reason,
    agora.ClientRoleType role,
  ) {
    _confirmedRole = role;
    final confirmation = _roleConfirmation;
    if (confirmation != null && !confirmation.isCompleted) {
      confirmation.completeError(
        RealtimeException(
          code: RealtimeErrorCode.providerError,
          message: 'Agora rejected the role transition.',
          providerId: providerId,
          details: reason,
          recoverable: true,
        ),
      );
    }
  }

  @override
  Future<MediaSession> switchRole(MediaRole targetRole) async {
    _ensureActive();
    if (targetRole == role) return this;
    final current = _joinInfo;
    final callback = _changeRole;
    if (!supportsRoleSwitch ||
        current == null ||
        callback == null ||
        targetRole == MediaRole.host ||
        _roleConfirmation != null) {
      throw const RealtimeException(
        code: RealtimeErrorCode.invalidState,
        message: 'Agora role transition is unavailable.',
        providerId: _agoraProviderId,
      );
    }
    final engine = _requireEngine();
    final next = await callback(targetRole);
    if (next is! AgoraJoinInfo ||
        next.role != targetRole ||
        next.uid != current.uid ||
        next.appId != current.appId ||
        next.channelName != current.channelName ||
        next.roomCode != current.roomCode ||
        !next.dynamicLiveRoles) {
      throw const RealtimeException(
        code: RealtimeErrorCode.invalidArgument,
        message: 'Agora role credentials changed the active channel or UID.',
        providerId: _agoraProviderId,
      );
    }
    _ensureActive();
    final nativeRole = targetRole == MediaRole.viewer
        ? agora.ClientRoleType.clientRoleAudience
        : agora.ClientRoleType.clientRoleBroadcaster;
    // Stop capture while the previous publishing role is still active.
    if (targetRole == MediaRole.viewer && _canPublish) {
      if (_publishing._localScreenShareEnabled) {
        await _publishing.setScreenShareEnabledInternal(false);
      }
      if (!_publishing._localMuted) await _publishing.setMutedInternal(true);
      if (_publishing._localVideoEnabled) {
        await _publishing.setVideoEnabledInternal(false);
      }
      await _publishing.detachProcessedVideoSource();
    }
    // Explicitly disable every source during the transition. Updating the
    // token and role in one documented channel-options call avoids a window
    // where the supplier role and publishing configuration disagree.
    final confirmation = Completer<void>();
    _roleConfirmation = confirmation;
    _expectedRole = nativeRole;
    final confirmed = confirmation.future.timeout(const Duration(seconds: 8));
    // Install the error handler before the supplier call can emit callbacks.
    unawaited(
      confirmed.then<void>((_) {}, onError: (Object _, StackTrace __) {}),
    );
    try {
      await engine.updateChannelMediaOptions(
        agora.ChannelMediaOptions(
          token: next.token,
          clientRoleType: nativeRole,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
          publishMicrophoneTrack: false,
          publishCameraTrack: false,
          publishCustomVideoTrack: false,
          publishScreenCaptureAudio: false,
          publishScreenCaptureVideo: false,
          publishScreenTrack: false,
        ),
      );
      if (_confirmedRole == nativeRole && !confirmation.isCompleted) {
        confirmation.complete();
      }
      await confirmed;
      _ensureActive();
      if (!identical(engine, _engine)) {
        throw const RealtimeException(
          code: RealtimeErrorCode.cancelled,
          message: 'Agora connection changed during role transition.',
        );
      }
      _role = targetRole;
      _joinInfo = next;
      _capabilities = _capabilitiesForRole(targetRole);
      _data._dataStreamId = null;
      _mapper._updateLocalParticipant();
      _refreshSnapshot(clearLastError: true);
      return this;
    } catch (error, stack) {
      // If demotion fails, keep publication controls closed until retry.
      if (targetRole == MediaRole.viewer) {
        _capabilities = _capabilitiesForRole(MediaRole.viewer);
        _refreshSnapshot();
      }
      throw _mapError(error, 'switchRole', stack: stack);
    } finally {
      if (!confirmation.isCompleted) confirmation.complete();
      _roleConfirmation = null;
      _expectedRole = null;
    }
  }
}
