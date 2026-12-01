import '../model/media_role.dart';
import 'media_join_info.dart';
import 'media_session.dart';

/// Fetches fresh provider join credentials for an authorized role transition.
typedef MediaRoleChangeCallback =
    Future<MediaJoinInfo> Function(MediaRole targetRole);

/// Actual availability of an in-place transition, including runtime support.
abstract interface class MediaRoleSwitchAvailability {
  bool get supportsRoleSwitch;
}

/// Explicit opt-in for adapters that can safely recreate a media connection
/// with refreshed credentials while retaining the logical room identity.
abstract interface class MediaRoleReconnectFactory {
  bool get supportsRoleReconnect;
}

/// Prepares the replacement before disconnecting the current media connection.
typedef MediaRoleReconnect =
    Future<MediaRoleConnection> Function(MediaRole target);

class MediaRoleConnection {
  const MediaRoleConnection(this.session, this.joinInfo);
  final MediaSession session;
  final MediaJoinInfo joinInfo;
}

/// Optional capability for sessions that support live role transitions (such as
/// promoting a livestream viewer to co-host or returning to viewer).
abstract interface class MediaRoleSwitchable {
  void setRoleChangeCallback(MediaRoleChangeCallback? callback);

  /// Switches the active participant role and returns the active [MediaSession]
  /// matching the updated role (e.g. [InteractiveMediaSession] vs
  /// [BroadcastViewerSession]).
  Future<MediaSession> switchRole(MediaRole targetRole);
}

/// Acquires or revokes an auxiliary publishing token (e.g. a secondary `#content`
/// screen-share stream on single-track-per-token stages such as AWS IVS).
typedef MediaAuxiliaryTokenCallback =
    Future<Map<String, dynamic>> Function({required String action});

/// Optional capability for sessions that consume an auxiliary screen-share token.
abstract interface class MediaAuxiliaryTokenConsumer {
  void setAuxiliaryTokenCallback(MediaAuxiliaryTokenCallback? callback);
}
