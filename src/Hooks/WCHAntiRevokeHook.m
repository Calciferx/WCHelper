#import "WCHAntiRevokeHook.h"
#import "../Common/WCHRuntimeUtils.h"
#import "../Common/WCHWeChatHeaders.h"
#import "../Core/WCHConfigManager.h"

static void (*gOrigOnRevokeMsg)(id, SEL, id) = NULL;

static NSString *WCHExtractXMLTagValue(NSString *xml, NSString *tag) {
    if (xml.length == 0 || tag.length == 0) return nil;
    NSString *openTag = [NSString stringWithFormat:@"<%@>", tag];
    NSString *closeTag = [NSString stringWithFormat:@"</%@>", tag];

    NSRange startRange = [xml rangeOfString:openTag];
    if (startRange.location == NSNotFound) return nil;

    NSUInteger valueStart = NSMaxRange(startRange);
    NSRange searchRange = NSMakeRange(valueStart, xml.length - valueStart);
    NSRange endRange = [xml rangeOfString:closeTag options:0 range:searchRange];
    if (endRange.location == NSNotFound) return nil;

    NSString *raw = [xml substringWithRange:NSMakeRange(valueStart, endRange.location - valueStart)];
    raw = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    // Unwrap <![CDATA[...]]> if present
    if ([raw hasPrefix:@"<![CDATA["] && [raw hasSuffix:@"]]>"] && raw.length >= 12) {
        raw = [raw substringWithRange:NSMakeRange(9, raw.length - 12)];
    }

    // Unescape common XML entities
    NSMutableString *unescaped = [raw mutableCopy];
    [unescaped replaceOccurrencesOfString:@"&quot;" withString:@"\"" options:0 range:NSMakeRange(0, unescaped.length)];
    [unescaped replaceOccurrencesOfString:@"&apos;" withString:@"'" options:0 range:NSMakeRange(0, unescaped.length)];
    [unescaped replaceOccurrencesOfString:@"&lt;" withString:@"<" options:0 range:NSMakeRange(0, unescaped.length)];
    [unescaped replaceOccurrencesOfString:@"&gt;" withString:@">" options:0 range:NSMakeRange(0, unescaped.length)];
    [unescaped replaceOccurrencesOfString:@"&amp;" withString:@"&" options:0 range:NSMakeRange(0, unescaped.length)];
    return [unescaped copy];
}

static void WCH_onRevokeMsg(id self, SEL _cmd, id msgWrapObj) {
    WCHConfigManager *cfg = [WCHConfigManager shared];
    if (!cfg.antiRevokeEnabled || !msgWrapObj) {
        if (gOrigOnRevokeMsg) gOrigOnRevokeMsg(self, _cmd, msgWrapObj);
        return;
    }

    CMessageWrap *msgWrap = (CMessageWrap *)msgWrapObj;
    NSString *xml = [msgWrap respondsToSelector:@selector(m_nsContent)] ? msgWrap.m_nsContent : nil;
    if (xml.length == 0 || [xml rangeOfString:@"revokemsg"].location == NSNotFound) {
        if (gOrigOnRevokeMsg) gOrigOnRevokeMsg(self, _cmd, msgWrapObj);
        return;
    }

    NSString *session = WCHExtractXMLTagValue(xml, @"session");
    NSString *newMsgIdStr = WCHExtractXMLTagValue(xml, @"newmsgid");
    NSString *replaceMsg = WCHExtractXMLTagValue(xml, @"replacemsg");
    long long svrId = newMsgIdStr.longLongValue;

    if (session.length == 0) {
        if (gOrigOnRevokeMsg) gOrigOnRevokeMsg(self, _cmd, msgWrapObj);
        return;
    }

    CMessageMgr *msgMgr = WCHGetService(@"CMessageMgr");
    CMessageWrap *origMsg = nil;
    if (msgMgr && svrId > 0 && [msgMgr respondsToSelector:@selector(GetMsg:n64SvrID:)]) {
        origMsg = [msgMgr GetMsg:session n64SvrID:svrId];
    }

    NSString *selfUser = WCHCurrentUserName();
    BOOL isSelfRevoke = NO;
    if (origMsg && selfUser.length > 0 && [origMsg respondsToSelector:@selector(m_nsFromUsr)]) {
        if ([origMsg.m_nsFromUsr isEqualToString:selfUser]) {
            isSelfRevoke = YES;
        }
    }
    if (!isSelfRevoke && replaceMsg.length > 0) {
        if ([replaceMsg hasPrefix:@"你撤回"] || [replaceMsg hasPrefix:@"You recalled"]) {
            isSelfRevoke = YES;
        }
    }

    if (isSelfRevoke && !cfg.antiRevokeSelfEnabled) {
        WCHLog(@"AntiRevoke: allowing self-revoke in session %@", session);
        if (gOrigOnRevokeMsg) gOrigOnRevokeMsg(self, _cmd, msgWrapObj);
        return;
    }

    WCHLog(@"AntiRevoke: intercepted revoke in session=%@ svrId=%lld replaceMsg=%@", session, svrId, replaceMsg ?: @"(nil)");

    // Construct a local system tip message so the original message stays intact
    Class wrapClass = NSClassFromString(@"CMessageWrap");
    if (wrapClass && msgMgr && [msgMgr respondsToSelector:@selector(AddLocalMsg:MsgWrap:fixTime:NewMsgArriveNotify:)]) {
        CMessageWrap *tipWrap = [[wrapClass alloc] initWithMsgType:10000];
        if (tipWrap) {
            tipWrap.m_nsFromUsr = session;
            tipWrap.m_nsToUsr = selfUser ?: @"";
            tipWrap.m_uiStatus = 4;
            if (origMsg && [origMsg respondsToSelector:@selector(m_uiCreateTime)] && origMsg.m_uiCreateTime > 0) {
                tipWrap.m_uiCreateTime = origMsg.m_uiCreateTime;
            } else if ([msgWrap respondsToSelector:@selector(m_uiCreateTime)]) {
                tipWrap.m_uiCreateTime = msgWrap.m_uiCreateTime;
            }
            NSString *tipText = replaceMsg.length > 0
                ? [NSString stringWithFormat:@"已防撤回：%@", replaceMsg]
                : @"已拦截一条撤回消息";
            tipWrap.m_nsContent = tipText;
            [msgMgr AddLocalMsg:session MsgWrap:tipWrap fixTime:YES NewMsgArriveNotify:NO];
        }
    }
}

@implementation WCHAntiRevokeHook

+ (void)install {
    Class cls = NSClassFromString(@"MessageRevokeMgr");
    BOOL ok = WCHHookInstanceMethod(cls,
                                    @selector(onRevokeMsg:),
                                    (IMP)WCH_onRevokeMsg,
                                    (IMP *)&gOrigOnRevokeMsg);
    if (!ok) {
        // Fallback for slightly older WeChat 8.0.x versions where onRevokeMsg: lives on CMessageMgr.
        Class legacyCls = NSClassFromString(@"CMessageMgr");
        WCHHookInstanceMethod(legacyCls,
                              @selector(onRevokeMsg:),
                              (IMP)WCH_onRevokeMsg,
                              (IMP *)&gOrigOnRevokeMsg);
    }
}

@end
