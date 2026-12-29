#import <Foundation/Foundation.h>
#import "Common/WCHRuntimeUtils.h"
#import "Core/WCHConfigManager.h"
#import "Hooks/WCHAntiRevokeHook.h"
#import "Hooks/WCHTypingStatusHook.h"
#import "Hooks/WCHIpadModeHook.h"
#import "Hooks/WCHMomentsFilterHook.h"
#import "Hooks/WCHSettingsHook.h"

static void WCHInstallAllHooks(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *ver = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown";
        WCHLog(@"=== WCHelper loaded (WeChat %@, log=%@) ===", ver, WCHLogFilePath());
        (void)[WCHConfigManager shared];
        [WCHIpadModeHook install];
        [WCHAntiRevokeHook install];
        [WCHTypingStatusHook install];
        [WCHMomentsFilterHook install];
        [WCHSettingsHook install];
        WCHLog(@"=== WCHelper all hooks initialized ===");
    });
}

__attribute__((constructor))
static void WCHelperConstructor(void) {
    @autoreleasepool {
        WCHInstallAllHooks();
    }
}
