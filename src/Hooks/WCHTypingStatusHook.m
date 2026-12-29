#import "WCHTypingStatusHook.h"
#import "../Common/WCHRuntimeUtils.h"
#import "../Common/WCHWeChatHeaders.h"
#import "../Core/WCHConfigManager.h"

static BOOL (*gOrigSendChatStatusInternal)(id, SEL, unsigned int) = NULL;
static void (*gOrigTrySendTyping)(id, SEL, int) = NULL;
static void (*gOrigTrySendClearTyping)(id, SEL) = NULL;

static BOOL WCH_sendChatStatusInternal(id self, SEL _cmd, unsigned int status) {
    if ([WCHConfigManager shared].hideTypingStatusEnabled) {
        return NO;
    }
    return gOrigSendChatStatusInternal ? gOrigSendChatStatusInternal(self, _cmd, status) : NO;
}

static void WCH_trySendTyping(id self, SEL _cmd, int status) {
    if ([WCHConfigManager shared].hideTypingStatusEnabled) {
        return;
    }
    if (gOrigTrySendTyping) gOrigTrySendTyping(self, _cmd, status);
}

static void WCH_trySendClearTyping(id self, SEL _cmd) {
    if ([WCHConfigManager shared].hideTypingStatusEnabled) {
        return;
    }
    if (gOrigTrySendClearTyping) gOrigTrySendClearTyping(self, _cmd);
}

@implementation WCHTypingStatusHook

+ (void)install {
    Class cls = NSClassFromString(@"TypingController");
    WCHHookInstanceMethod(cls,
                          @selector(sendChatStatusInternal:),
                          (IMP)WCH_sendChatStatusInternal,
                          (IMP *)&gOrigSendChatStatusInternal);
    WCHHookInstanceMethod(cls,
                          @selector(trySendTyping:),
                          (IMP)WCH_trySendTyping,
                          (IMP *)&gOrigTrySendTyping);
    WCHHookInstanceMethod(cls,
                          @selector(trySendClearTyping),
                          (IMP)WCH_trySendClearTyping,
                          (IMP *)&gOrigTrySendClearTyping);
}

@end
