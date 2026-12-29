#import "WCHMomentsFilterHook.h"
#import "../Common/WCHRuntimeUtils.h"
#import "../Common/WCHWeChatHeaders.h"
#import "../Core/WCHConfigManager.h"
#import "../Core/WCHMomentsRuleEngine.h"

static BOOL (*gOrigFilterTimelineItem)(id, SEL, id) = NULL;

static void (*gOrigOnFirstPageUpdated)(id, SEL, unsigned long long, BOOL, id, id, unsigned int, id, id, id) = NULL;
static void (*gOrigOnNextPageUpdated)(id, SEL, unsigned long long, id, id, unsigned int, id) = NULL;
static void (*gOrigOnPrePageUpdated)(id, SEL, unsigned long long, id, id, unsigned int, id) = NULL;
static void (*gOrigOnAdPullWithAdDatas)(id, SEL, id) = NULL;
static void (*gOrigUpdateAdvertiseDataList)(id, SEL, id) = NULL;

static NSUInteger WCHCountIfArray(id obj) {
    return [obj isKindOfClass:[NSArray class]] ? [(NSArray *)obj count] : 0;
}

static void WCH_onFirstPageUpdated(id self, SEL _cmd,
                                   unsigned long long arg1,
                                   BOOL dataChanged,
                                   id datas,
                                   id adDatas,
                                   unsigned int changedTime,
                                   id feedIds,
                                   id feedFlags,
                                   id wsInfos) {
    if ([WCHConfigManager shared].blockMomentsAdsEnabled && WCHCountIfArray(adDatas) > 0) {
        NSUInteger n = WCHCountIfArray(adDatas);
        for (NSUInteger i = 0; i < n; i++) {
            [[WCHConfigManager shared] incrementBlockedAdCount];
        }
        WCHLog(@"MomentsAdBlock: stripped %lu ads from first page", (unsigned long)n);
        adDatas = nil;
    }
    if (gOrigOnFirstPageUpdated) {
        gOrigOnFirstPageUpdated(self, _cmd, arg1, dataChanged, datas, adDatas, changedTime, feedIds, feedFlags, wsInfos);
    }
}

static void WCH_onNextPageUpdated(id self, SEL _cmd,
                                  unsigned long long arg1,
                                  id datas,
                                  id adDatas,
                                  unsigned int changedTime,
                                  id wsInfos) {
    if ([WCHConfigManager shared].blockMomentsAdsEnabled && WCHCountIfArray(adDatas) > 0) {
        NSUInteger n = WCHCountIfArray(adDatas);
        for (NSUInteger i = 0; i < n; i++) {
            [[WCHConfigManager shared] incrementBlockedAdCount];
        }
        WCHLog(@"MomentsAdBlock: stripped %lu ads from next page", (unsigned long)n);
        adDatas = nil;
    }
    if (gOrigOnNextPageUpdated) {
        gOrigOnNextPageUpdated(self, _cmd, arg1, datas, adDatas, changedTime, wsInfos);
    }
}

static void WCH_onPrePageUpdated(id self, SEL _cmd,
                                 unsigned long long arg1,
                                 id datas,
                                 id adDatas,
                                 unsigned int changedTime,
                                 id wsInfos) {
    if ([WCHConfigManager shared].blockMomentsAdsEnabled && WCHCountIfArray(adDatas) > 0) {
        NSUInteger n = WCHCountIfArray(adDatas);
        for (NSUInteger i = 0; i < n; i++) {
            [[WCHConfigManager shared] incrementBlockedAdCount];
        }
        WCHLog(@"MomentsAdBlock: stripped %lu ads from pre page", (unsigned long)n);
        adDatas = nil;
    }
    if (gOrigOnPrePageUpdated) {
        gOrigOnPrePageUpdated(self, _cmd, arg1, datas, adDatas, changedTime, wsInfos);
    }
}

static void WCH_onAdPullWithAdDatas(id self, SEL _cmd, id adDatas) {
    if ([WCHConfigManager shared].blockMomentsAdsEnabled) {
        NSUInteger n = WCHCountIfArray(adDatas);
        for (NSUInteger i = 0; i < n; i++) {
            [[WCHConfigManager shared] incrementBlockedAdCount];
        }
        if (n > 0) {
            WCHLog(@"MomentsAdBlock: blocked ad pull (%lu items)", (unsigned long)n);
        }
        return;
    }
    if (gOrigOnAdPullWithAdDatas) gOrigOnAdPullWithAdDatas(self, _cmd, adDatas);
}

static void WCH_updateAdvertiseDataList(id self, SEL _cmd, id adDatas) {
    if ([WCHConfigManager shared].blockMomentsAdsEnabled) {
        return;
    }
    if (gOrigUpdateAdvertiseDataList) gOrigUpdateAdvertiseDataList(self, _cmd, adDatas);
}

static BOOL WCH_filterTimelineItem(id self, SEL _cmd, id dataItem) {
    BOOL origFiltered = gOrigFilterTimelineItem ? gOrigFilterTimelineItem(self, _cmd, dataItem) : NO;
    if (origFiltered || !dataItem) {
        return origFiltered;
    }

    WCHConfigManager *cfg = [WCHConfigManager shared];
    if (!cfg.blockMomentsAdsEnabled && !cfg.filterMomentsMarketingEnabled) {
        return NO;
    }

    WCHMomentSnapshot *snap = [WCHMomentsRuleEngine snapshotFromDataItem:dataItem];
    WCHFilterDecision *decision = [WCHMomentsRuleEngine evaluateSnapshot:snap withConfig:cfg];
    if (decision.shouldFilter) {
        WCHFilterRecord *rec = [[WCHFilterRecord alloc] init];
        rec.tid = snap.tid ?: @"";
        rec.authorWxid = snap.authorWxid ?: @"";
        rec.authorName = snap.authorRemark.length > 0 ? snap.authorRemark : (snap.authorNickname ?: snap.authorWxid ?: @"未知用户");
        rec.reason = decision.reason ?: @"规则命中";
        rec.sourceLabel = snap.primarySourceLabel ?: @"";

        NSString *preview = snap.contentDesc.length > 0 ? snap.contentDesc : (snap.linkTitle ?: snap.finderDesc ?: @"[无文案动态]");
        if (preview.length > 80) {
            preview = [[preview substringToIndex:80] stringByAppendingString:@"..."];
        }
        rec.preview = preview;
        rec.timestamp = [NSDate date];

        if (decision.isAdMatch) {
            [cfg incrementBlockedAdCount];
        }
        [cfg recordFilteredItem:rec];
        WCHLog(@"MomentsFilter: hid tid=%@ author=%@ reason=%@ source=%@",
               rec.tid, rec.authorName, rec.reason, rec.sourceLabel);
        return YES;
    }

    return NO;
}

@implementation WCHMomentsFilterHook

+ (void)reloadMomentsTimeline {
    dispatch_async(dispatch_get_main_queue(), ^{
        WCFacade *facade = WCHGetService(@"WCFacade");
        if (!facade) return;
        if ([facade respondsToSelector:@selector(reloadTimelineDataItems)]) {
            [facade reloadTimelineDataItems];
            WCHLog(@"MomentsFilter: triggered WCFacade reloadTimelineDataItems");
        } else if ([facade respondsToSelector:@selector(reinitTimelineDataItems)]) {
            [facade reinitTimelineDataItems];
            WCHLog(@"MomentsFilter: triggered WCFacade reinitTimelineDataItems");
        }
    });
}

+ (void)install {
    Class facadeCls = NSClassFromString(@"WCFacade");
    WCHHookInstanceMethod(facadeCls,
                          @selector(filterTimelineItem:),
                          (IMP)WCH_filterTimelineItem,
                          (IMP *)&gOrigFilterTimelineItem);

    Class timelineMgrCls = NSClassFromString(@"WCTimelineMgr");
    WCHHookInstanceMethod(timelineMgrCls,
                          @selector(onFirstPageUpdated:dataChanged:datas:adDatas:changedTime:feedIds:feedFlags:wsInfos:),
                          (IMP)WCH_onFirstPageUpdated,
                          (IMP *)&gOrigOnFirstPageUpdated);
    WCHHookInstanceMethod(timelineMgrCls,
                          @selector(onNextPageUpdated:datas:adDatas:changedTime:wsInfos:),
                          (IMP)WCH_onNextPageUpdated,
                          (IMP *)&gOrigOnNextPageUpdated);
    WCHHookInstanceMethod(timelineMgrCls,
                          @selector(onPrePageUpdated:datas:adDatas:changedTime:wsInfos:),
                          (IMP)WCH_onPrePageUpdated,
                          (IMP *)&gOrigOnPrePageUpdated);
    WCHHookInstanceMethod(timelineMgrCls,
                          @selector(onAdPullWithAdDatas:),
                          (IMP)WCH_onAdPullWithAdDatas,
                          (IMP *)&gOrigOnAdPullWithAdDatas);
    WCHHookInstanceMethod(timelineMgrCls,
                          @selector(updateAdvertiseDataList:),
                          (IMP)WCH_updateAdvertiseDataList,
                          (IMP *)&gOrigUpdateAdvertiseDataList);

    [[NSNotificationCenter defaultCenter] addObserverForName:WCHMomentsRulesDidChangeNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification * _Nonnull note) {
        [WCHMomentsFilterHook reloadMomentsTimeline];
    }];
}

@end
