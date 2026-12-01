import 'dart:async';

import 'package:flutter_realtime_media_core/flutter_realtime_media_core.dart';

/// Single owner of a Pre-Join media preview and its optional failure stream.
///
/// UI, device selectors and SDK entry code can all request release without
/// disposing the same camera/microphone capture twice.
class PreJoinPreviewOwner {
  MediaLocalPreviewSession? _session;
  StreamSubscription<RealtimeException>? _failures;
  Future<void>? _releaseFuture;
  Future<void>? _disposeFuture;
  bool get canBind =>
      _disposeFuture == null &&
      _session == null &&
      _failures == null &&
      _releaseFuture == null;

  MediaLocalPreviewSession? get session => _session;

  void bind(
    MediaLocalPreviewSession? preview, {
    required void Function(RealtimeException error) onFailure,
  }) {
    if (_disposeFuture != null) {
      throw const RealtimeException(
        code: RealtimeErrorCode.invalidState,
        message: 'prejoin.preview.bind',
      );
    }
    if (_session != null || _failures != null || _releaseFuture != null) {
      throw StateError('Release the current local preview before rebinding.');
    }
    _session = preview;
    if (preview is MediaLocalPreviewFailureEvents) {
      final events = preview as MediaLocalPreviewFailureEvents;
      _failures = events.failures.listen((RealtimeException error) {
        if (identical(_session, preview)) onFailure(error);
      });
    }
  }

  Future<void> release() {
    final inFlight = _releaseFuture;
    if (inFlight != null) return inFlight;
    final failures = _failures;
    final preview = _session;
    // Clear ownership first, so racing leave/dispose cannot double-release.
    _session = null;
    _failures = null;
    if (failures == null && preview == null) return Future<void>.value();
    final releasing = _releaseAssets(failures, preview);
    _releaseFuture = releasing;
    // Concurrent callers must observe the same release completion before a
    // replacement preview can be bound. Retain a failed release so retry
    // cannot start another capture when the old hardware owner is unknown.
    unawaited(
      releasing.then<void>(
        (_) => _releaseFuture = null,
        onError: (Object _, StackTrace __) {},
      ),
    );
    return releasing;
  }

  Future<void> dispose() => _disposeFuture ??= release();

  Future<void> _releaseAssets(
    StreamSubscription<RealtimeException>? failures,
    MediaLocalPreviewSession? preview,
  ) async {
    final cleanup = Cleanup();
    if (failures != null) {
      await cleanup.run('prejoin.failures', failures.cancel);
    }
    await cleanup.run('prejoin.preview', () async {
      await preview?.dispose();
    });
    cleanup.finish(domain: 'media.prejoin');
  }
}
