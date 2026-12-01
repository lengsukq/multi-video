#import <Flutter/Flutter.h>

@interface DeferredProviderRegistrant : NSObject
+ (void)registerWithRegistry:(NSObject<FlutterPluginRegistry> *)registry;
+ (BOOL)activateProvider:(NSString *)provider registry:(NSObject<FlutterPluginRegistry> *)registry;
@end

