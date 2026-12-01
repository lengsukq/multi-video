#import "DeferredProviderRegistrant.h"

#if __has_include(<agora_chat_sdk_ios/ImFlutterSdkPlugin.h>)
#import <agora_chat_sdk_ios/ImFlutterSdkPlugin.h>
#else
@import agora_chat_sdk_ios;
#endif

#if __has_include(<agora_rtc_engine/AgoraRtcNgPlugin.h>)
#import <agora_rtc_engine/AgoraRtcNgPlugin.h>
#else
@import agora_rtc_engine;
#endif

#if __has_include(<connectivity_plus/ConnectivityPlusPlugin.h>)
#import <connectivity_plus/ConnectivityPlusPlugin.h>
#else
@import connectivity_plus;
#endif

#if __has_include(<device_info_plus/FPPDeviceInfoPlusPlugin.h>)
#import <device_info_plus/FPPDeviceInfoPlusPlugin.h>
#else
@import device_info_plus;
#endif

#if __has_include(<flutter_aws_chime/FlutterAwsChimePlugin.h>)
#import <flutter_aws_chime/FlutterAwsChimePlugin.h>
#else
@import flutter_aws_chime;
#endif

#if __has_include(<flutter_realtime_chat_ivs/FlutterRealtimeChatIvsPlugin.h>)
#import <flutter_realtime_chat_ivs/FlutterRealtimeChatIvsPlugin.h>
#else
@import flutter_realtime_chat_ivs;
#endif

#if __has_include(<flutter_realtime_media_agora/FlutterRealtimeMediaAgoraPlugin.h>)
#import <flutter_realtime_media_agora/FlutterRealtimeMediaAgoraPlugin.h>
#else
@import flutter_realtime_media_agora;
#endif

#if __has_include(<flutter_realtime_media_artc/FlutterRealtimeMediaArtcPlugin.h>)
#import <flutter_realtime_media_artc/FlutterRealtimeMediaArtcPlugin.h>
#else
@import flutter_realtime_media_artc;
#endif

#if __has_include(<flutter_realtime_media_ivs/FlutterRealtimeMediaIvsPlugin.h>)
#import <flutter_realtime_media_ivs/FlutterRealtimeMediaIvsPlugin.h>
#else
@import flutter_realtime_media_ivs;
#endif

#if __has_include(<flutter_realtime_media_livekit/FlutterRealtimeMediaLivekitPlugin.h>)
#import <flutter_realtime_media_livekit/FlutterRealtimeMediaLivekitPlugin.h>
#else
@import flutter_realtime_media_livekit;
#endif

#if __has_include(<flutter_realtime_media_trtc/FlutterRealtimeMediaTrtcPlugin.h>)
#import <flutter_realtime_media_trtc/FlutterRealtimeMediaTrtcPlugin.h>
#else
@import flutter_realtime_media_trtc;
#endif

#if __has_include(<flutter_realtime_processed_video/FlutterRealtimeProcessedVideoPlugin.h>)
#import <flutter_realtime_processed_video/FlutterRealtimeProcessedVideoPlugin.h>
#else
@import flutter_realtime_processed_video;
#endif

#if __has_include(<flutter_realtime_video_effects/FlutterRealtimeVideoEffectsPlugin.h>)
#import <flutter_realtime_video_effects/FlutterRealtimeVideoEffectsPlugin.h>
#else
@import flutter_realtime_video_effects;
#endif

#if __has_include(<flutter_webrtc/FlutterWebRTCPlugin.h>)
#import <flutter_webrtc/FlutterWebRTCPlugin.h>
#else
@import flutter_webrtc;
#endif

#if __has_include(<integration_test/IntegrationTestPlugin.h>)
#import <integration_test/IntegrationTestPlugin.h>
#else
@import integration_test;
#endif

#if __has_include(<iris_method_channel/IrisMethodChannelPlugin.h>)
#import <iris_method_channel/IrisMethodChannelPlugin.h>
#else
@import iris_method_channel;
#endif

#if __has_include(<livekit_client/LiveKitPlugin.h>)
#import <livekit_client/LiveKitPlugin.h>
#else
@import livekit_client;
#endif

#if __has_include(<permission_handler_apple/PermissionHandlerPlugin.h>)
#import <permission_handler_apple/PermissionHandlerPlugin.h>
#else
@import permission_handler_apple;
#endif

#if __has_include(<shared_preferences_foundation/SharedPreferencesPlugin.h>)
#import <shared_preferences_foundation/SharedPreferencesPlugin.h>
#else
@import shared_preferences_foundation;
#endif

#if __has_include(<super_player/SuperPlayerPlugin.h>)
#import <super_player/SuperPlayerPlugin.h>
#else
@import super_player;
#endif

#if __has_include(<tencent_cloud_chat_sdk/TencentCloudChatSdkPlugin.h>)
#import <tencent_cloud_chat_sdk/TencentCloudChatSdkPlugin.h>
#else
@import tencent_cloud_chat_sdk;
#endif

#if __has_include(<tencent_rtc_sdk/TencentRTCCloud.h>)
#import <tencent_rtc_sdk/TencentRTCCloud.h>
#else
@import tencent_rtc_sdk;
#endif

#if __has_include(<url_launcher_ios/URLLauncherPlugin.h>)
#import <url_launcher_ios/URLLauncherPlugin.h>
#else
@import url_launcher_ios;
#endif

// Registration is per Flutter engine. Inactive vendor plugins never receive
// a registrar, create an instance, or install their method channel at startup.
// Linked SDK binaries are still loaded by iOS; registration is not dlopen.
#define REGISTER_PLUGIN(Type) do { \
    NSString *key = @#Type; \
    if (![registry hasPlugin:key]) { \
        [Type registerWithRegistrar:[registry registrarForPlugin:key]]; \
    } \
} while (0)

@implementation DeferredProviderRegistrant

+ (void)registerWithRegistry:(NSObject<FlutterPluginRegistry> *)registry {
    REGISTER_PLUGIN(ConnectivityPlusPlugin);
    REGISTER_PLUGIN(FPPDeviceInfoPlusPlugin);
    REGISTER_PLUGIN(FlutterRealtimeProcessedVideoPlugin);
    REGISTER_PLUGIN(IntegrationTestPlugin);
    REGISTER_PLUGIN(PermissionHandlerPlugin);
    REGISTER_PLUGIN(SharedPreferencesPlugin);
    REGISTER_PLUGIN(URLLauncherPlugin);
    NSObject<FlutterPluginRegistrar> *registrar =
        [registry registrarForPlugin:@"DeferredProviderRegistrant"];
    FlutterMethodChannel *channel = [FlutterMethodChannel
        methodChannelWithName:@"flutter_realtime/demo_provider_activation"
        binaryMessenger:registrar.messenger];
    [channel setMethodCallHandler:^(FlutterMethodCall *call, FlutterResult result) {
        if (![call.method isEqualToString:@"activate"]) {
            result(FlutterMethodNotImplemented);
            return;
        }
        NSString *provider = [call.arguments isKindOfClass:NSString.class] ? call.arguments : nil;
        if (!provider) {
            result([FlutterError errorWithCode:@"invalid_provider" message:@"A provider ID is required." details:nil]);
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![self activateProvider:provider registry:registry]) {
                result([FlutterError errorWithCode:@"unsupported_provider" message:@"No iOS plugin group for this provider." details:provider]);
                return;
            }
            NSLog(@"[ProviderActivation/iOS] ready: %@", provider);
            result(nil);
        });
    }];
}

+ (BOOL)activateProvider:(NSString *)provider registry:(NSObject<FlutterPluginRegistry> *)registry {
    if ([provider isEqualToString:@"preview"]) {
        REGISTER_PLUGIN(FlutterRealtimeVideoEffectsPlugin);
        return YES;
    }
    if ([provider isEqualToString:@"livekit"]) {
        REGISTER_PLUGIN(FlutterWebRTCPlugin);
        REGISTER_PLUGIN(LiveKitPlugin);
        REGISTER_PLUGIN(FlutterRealtimeMediaLivekitPlugin);
        return YES;
    }
    if ([provider isEqualToString:@"agora"]) {
        REGISTER_PLUGIN(IrisMethodChannelPlugin);
        REGISTER_PLUGIN(AgoraRtcNgPlugin);
        REGISTER_PLUGIN(FlutterRealtimeMediaAgoraPlugin);
        return YES;
    }
    if ([provider isEqualToString:@"trtc"]) {
        REGISTER_PLUGIN(TencentRTCCloud);
        REGISTER_PLUGIN(SuperPlayerPlugin);
        REGISTER_PLUGIN(FlutterRealtimeMediaTrtcPlugin);
        return YES;
    }
    if ([provider isEqualToString:@"artc"]) {
        REGISTER_PLUGIN(FlutterRealtimeMediaArtcPlugin);
        return YES;
    }
    if ([provider isEqualToString:@"chime"]) {
        REGISTER_PLUGIN(FlutterAwsChimePlugin);
        return YES;
    }
    if ([provider isEqualToString:@"ivs"]) {
        REGISTER_PLUGIN(FlutterRealtimeMediaIvsPlugin);
        return YES;
    }
    if ([provider isEqualToString:@"agora-chat"]) {
        REGISTER_PLUGIN(ImFlutterSdkPlugin);
        return YES;
    }
    if ([provider isEqualToString:@"ivs-chat"]) {
        REGISTER_PLUGIN(FlutterRealtimeChatIvsPlugin);
        return YES;
    }
    if ([provider isEqualToString:@"tencent-chat"]) {
        REGISTER_PLUGIN(TencentCloudChatSdkPlugin);
        return YES;
    }
    return NO;
}
@end

