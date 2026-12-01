import 'package:agora_rtc_engine/agora_rtc_engine.dart' as agora;
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_realtime_media_agora/flutter_realtime_media_agora.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('local and remote camera canvases explicitly disable mirroring', (
    tester,
  ) async {
    for (final local in [true, false]) {
      late agora.AgoraVideoView rendered;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            rendered =
                const AgoraTrackRenderer().buildViewWithFit(
                      context,
                      AgoraMediaVideoTrack(
                        engine: _Engine(),
                        channelId: 'live',
                        uid: 123,
                        local: local,
                      ),
                      fit: BoxFit.cover,
                    )
                    as agora.AgoraVideoView;
            return const SizedBox.shrink();
          },
        ),
      );
      expect(
        rendered.controller.canvas.mirrorMode,
        agora.VideoMirrorModeType.videoMirrorModeDisabled,
      );
      expect(
        rendered.controller.canvas.renderMode,
        agora.RenderModeType.renderModeHidden,
      );
      expect(
        rendered.controller.canvas.sourceType,
        local
            ? agora.VideoSourceType.videoSourceCamera
            : agora.VideoSourceType.videoSourceRemote,
      );
    }
  });

  testWidgets('native remote camera binds the decoded remote frame source', (
    tester,
  ) async {
    for (final platform in [
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.android,
      TargetPlatform.iOS,
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      try {
        late agora.AgoraVideoView view;
        await tester.pumpWidget(
          Builder(
            builder: (context) {
              view =
                  const AgoraTrackRenderer().buildViewWithFit(
                        context,
                        AgoraMediaVideoTrack(
                          engine: _Engine(),
                          channelId: 'live',
                          uid: 1396037038,
                          local: false,
                        ),
                      )
                      as agora.AgoraVideoView;
              return const SizedBox.shrink();
            },
          ),
        );
        expect(view.controller.canvas.uid, 1396037038);
        expect(view.controller.connection?.channelId, 'live');
        expect(
          view.controller.canvas.sourceType,
          agora.VideoSourceType.videoSourceRemote,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
  });

  testWidgets('iOS camera tiles never share mutable native view controllers', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final engine = _Engine();
      for (final local in [true, false]) {
        late agora.AgoraVideoView first;
        late agora.AgoraVideoView second;
        await tester.pumpWidget(
          Builder(
            builder: (context) {
              final track = AgoraMediaVideoTrack(
                engine: engine,
                channelId: 'live',
                uid: 123,
                local: local,
              );
              const renderer = AgoraTrackRenderer();
              first =
                  renderer.buildView(context, track) as agora.AgoraVideoView;
              second =
                  renderer.buildView(context, track) as agora.AgoraVideoView;
              return const SizedBox.shrink();
            },
          ),
        );
        expect(identical(first.controller, second.controller), isFalse);
        expect(first.controller.canvas.uid, second.controller.canvas.uid);
        expect(
          first.controller.canvas.sourceType,
          second.controller.canvas.sourceType,
        );
        expect(
          first.controller.connection?.channelId,
          second.controller.connection?.channelId,
        );
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('remote screen tracks attach Agora screen video, not camera', (
    tester,
  ) async {
    late agora.AgoraVideoView screenView;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          screenView =
              const AgoraTrackRenderer().buildViewWithFit(
                    context,
                    AgoraMediaVideoTrack(
                      engine: _Engine(),
                      channelId: 'live',
                      uid: 456,
                      local: false,
                      screenShare: true,
                    ),
                  )
                  as agora.AgoraVideoView;
          return const SizedBox.shrink();
        },
      ),
    );
    expect(
      screenView.controller.canvas.sourceType,
      agora.VideoSourceType.videoSourceScreen,
    );
  });
}

class _Engine extends Fake implements agora.RtcEngine {}
