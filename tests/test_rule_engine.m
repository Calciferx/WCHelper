#import <Foundation/Foundation.h>
#import "../src/Core/WCHConfigManager.h"
#import "../src/Core/WCHMomentsRuleEngine.h"

#define ASSERT_TRUE(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: %s (line %d)\n", msg, __LINE__); \
        return 1; \
    } \
} while (0)

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *tmpCfg = [NSTemporaryDirectory() stringByAppendingPathComponent:
                            [NSString stringWithFormat:@"wchelper_test_%d.json", getpid()]];
        [[NSFileManager defaultManager] removeItemAtPath:tmpCfg error:nil];
        [WCHConfigManager setCustomConfigFilePath:tmpCfg];

        WCHConfigManager *cfg = [WCHConfigManager shared];
        cfg.blockMomentsAdsEnabled = YES;
        cfg.filterMomentsMarketingEnabled = YES;
        cfg.filterWeiShangEnabled = NO;

        [cfg addKeywordRule:@"微商"];
        [cfg addKeywordRule:@"/领券|返利|清仓/"];
        [cfg addKeywordRule:@"=限时秒杀"];
        [cfg addSourceRule:@"某营销公众号"];
        [cfg addSourceRule:@"gh_deadbeef1234"];
        [cfg addSourceRule:@"拼多多"];
        [cfg addSourceRule:@"promo.example.com"];
        [cfg addWhitelistedAuthor:@"老妈"];
        [cfg addWhitelistedAuthor:@"wxid_bestfriend"];

        // 1. Ad blocking
        WCHMomentSnapshot *ad = [[WCHMomentSnapshot alloc] init];
        ad.tid = @"1";
        ad.isAd = YES;
        ad.authorWxid = @"wxid_bestfriend"; // Even whitelisted/any ad should be blocked
        WCHFilterDecision *d1 = [WCHMomentsRuleEngine evaluateSnapshot:ad withConfig:cfg];
        ASSERT_TRUE(d1.shouldFilter && d1.isAdMatch, "Ad should be blocked");

        // 2. Plain keyword match in post text
        WCHMomentSnapshot *kw1 = [[WCHMomentSnapshot alloc] init];
        kw1.tid = @"2";
        kw1.authorWxid = @"wxid_seller";
        kw1.contentDesc = @"今日微商特惠，欢迎私聊";
        WCHFilterDecision *d2 = [WCHMomentsRuleEngine evaluateSnapshot:kw1 withConfig:cfg];
        ASSERT_TRUE(d2.shouldFilter && !d2.isAdMatch, "Plain keyword should match post text");

        // 3. Regex keyword match in forwarded link title
        WCHMomentSnapshot *kw2 = [[WCHMomentSnapshot alloc] init];
        kw2.tid = @"3";
        kw2.authorWxid = @"wxid_seller";
        kw2.linkTitle = @"双十二大促，点击领券立减50元";
        WCHFilterDecision *d3 = [WCHMomentsRuleEngine evaluateSnapshot:kw2 withConfig:cfg];
        ASSERT_TRUE(d3.shouldFilter, "Regex keyword should match forwarded link title");

        // 4. Exact match rule (=限时秒杀)
        WCHMomentSnapshot *kw3a = [[WCHMomentSnapshot alloc] init];
        kw3a.tid = @"4a";
        kw3a.authorWxid = @"wxid_seller";
        kw3a.contentDesc = @"限时秒杀活动开始了";
        ASSERT_TRUE(![WCHMomentsRuleEngine evaluateSnapshot:kw3a withConfig:cfg].shouldFilter,
                    "Exact rule must not match substring");

        WCHMomentSnapshot *kw3b = [[WCHMomentSnapshot alloc] init];
        kw3b.tid = @"4b";
        kw3b.authorWxid = @"wxid_seller";
        kw3b.contentDesc = @"限时秒杀";
        ASSERT_TRUE([WCHMomentsRuleEngine evaluateSnapshot:kw3b withConfig:cfg].shouldFilter,
                    "Exact rule must match exact string");

        // 5. Official Account forward source match (by name)
        WCHMomentSnapshot *mp1 = [[WCHMomentSnapshot alloc] init];
        mp1.tid = @"5";
        mp1.authorWxid = @"wxid_colleague";
        mp1.linkTitle = @"深度好文推荐";
        mp1.sourceCandidates = @[@"某营销公众号", @"mp.weixin.qq.com"];
        WCHFilterDecision *d5 = [WCHMomentsRuleEngine evaluateSnapshot:mp1 withConfig:cfg];
        ASSERT_TRUE(d5.shouldFilter, "Official account name source rule should filter");

        // 6. Official Account forward source match (by gh_ raw ID)
        WCHMomentSnapshot *mp2 = [[WCHMomentSnapshot alloc] init];
        mp2.tid = @"6";
        mp2.authorWxid = @"wxid_colleague";
        mp2.linkTitle = @"普通标题";
        mp2.sourceCandidates = @[@"无害名称", @"gh_deadbeef1234"];
        WCHFilterDecision *d6 = [WCHMomentsRuleEngine evaluateSnapshot:mp2 withConfig:cfg];
        ASSERT_TRUE(d6.shouldFilter, "Official account gh_id source rule should filter");

        // 7. Third-party app source match (拼多多)
        WCHMomentSnapshot *app1 = [[WCHMomentSnapshot alloc] init];
        app1.tid = @"7";
        app1.authorWxid = @"wxid_colleague";
        app1.sourceCandidates = @[@"拼多多"];
        ASSERT_TRUE([WCHMomentsRuleEngine evaluateSnapshot:app1 withConfig:cfg].shouldFilter,
                    "Third-party app source rule should filter");

        // 8. Domain source match
        WCHMomentSnapshot *dom1 = [[WCHMomentSnapshot alloc] init];
        dom1.tid = @"8";
        dom1.authorWxid = @"wxid_colleague";
        dom1.urlCandidates = @[@"https://promo.example.com/item/123"];
        ASSERT_TRUE([WCHMomentsRuleEngine evaluateSnapshot:dom1 withConfig:cfg].shouldFilter,
                    "Domain URL source rule should filter");

        // 9. Whitelisted author bypasses marketing filter
        WCHMomentSnapshot *wl = [[WCHMomentSnapshot alloc] init];
        wl.tid = @"9";
        wl.authorWxid = @"wxid_mom";
        wl.authorRemark = @"老妈";
        wl.contentDesc = @"帮我砍一刀领券";
        wl.sourceCandidates = @[@"拼多多"];
        ASSERT_TRUE(![WCHMomentsRuleEngine evaluateSnapshot:wl withConfig:cfg].shouldFilter,
                    "Whitelisted author should bypass marketing filter");

        // 10. Own posts are never filtered
        WCHMomentSnapshot *mine = [[WCHMomentSnapshot alloc] init];
        mine.tid = @"10";
        mine.isMine = YES;
        mine.contentDesc = @"微商广告测试";
        ASSERT_TRUE(![WCHMomentsRuleEngine evaluateSnapshot:mine withConfig:cfg].shouldFilter,
                    "Own post should never be filtered");

        // 11. Normal post passes through
        WCHMomentSnapshot *normal = [[WCHMomentSnapshot alloc] init];
        normal.tid = @"11";
        normal.authorWxid = @"wxid_friend";
        normal.contentDesc = @"周末去西湖散步，天气真好！";
        normal.sourceCandidates = @[@"技术周刊"];
        ASSERT_TRUE(![WCHMomentsRuleEngine evaluateSnapshot:normal withConfig:cfg].shouldFilter,
                    "Normal post should pass through");

        // 12. Selected-only scope filtering (contact tags / specific users)
        cfg.momentsFilterScopeMode = WCHMomentsFilterScopeSelectedOnly;
        [cfg addTargetContactTag:@"微商标签"];
        [cfg addTargetUser:@"推销员A"];

        // 12a. Friend NOT in selected tags/users should NOT be filtered even with keyword match
        WCHMomentSnapshot *outScope = [[WCHMomentSnapshot alloc] init];
        outScope.tid = @"12a";
        outScope.authorWxid = @"wxid_untagged";
        outScope.authorTags = @[@"同学"];
        outScope.contentDesc = @"微商特惠领券";
        ASSERT_TRUE(![WCHMomentsRuleEngine evaluateSnapshot:outScope withConfig:cfg].shouldFilter,
                    "Author outside selected scope must NOT be filtered");

        // 12b. Friend in selected Contact Tag SHOULD be filtered when rule matches
        WCHMomentSnapshot *inTag = [[WCHMomentSnapshot alloc] init];
        inTag.tid = @"12b";
        inTag.authorWxid = @"wxid_tagged";
        inTag.authorTags = @[@"同事", @"微商标签"];
        inTag.contentDesc = @"今日微商特惠";
        ASSERT_TRUE([WCHMomentsRuleEngine evaluateSnapshot:inTag withConfig:cfg].shouldFilter,
                    "Author in selected tag should be filtered when rule matches");

        // 12c. Individually specified target user SHOULD be filtered
        WCHMomentSnapshot *inUser = [[WCHMomentSnapshot alloc] init];
        inUser.tid = @"12c";
        inUser.authorWxid = @"wxid_sales";
        inUser.authorRemark = @"推销员A";
        inUser.contentDesc = @"点击领券立减";
        ASSERT_TRUE([WCHMomentsRuleEngine evaluateSnapshot:inUser withConfig:cfg].shouldFilter,
                    "Target user should be filtered when rule matches");

        // 12d. Whitelist still overrides selected tag
        WCHMomentSnapshot *wlOverride = [[WCHMomentSnapshot alloc] init];
        wlOverride.tid = @"12d";
        wlOverride.authorWxid = @"wxid_mom";
        wlOverride.authorRemark = @"老妈";
        wlOverride.authorTags = @[@"微商标签"];
        wlOverride.contentDesc = @"微商领券";
        ASSERT_TRUE(![WCHMomentsRuleEngine evaluateSnapshot:wlOverride withConfig:cfg].shouldFilter,
                    "Whitelist must take precedence over selected tag");

        // 12e. Ads are STILL blocked in SelectedOnly scope
        WCHMomentSnapshot *adInScope = [[WCHMomentSnapshot alloc] init];
        adInScope.tid = @"12e";
        adInScope.isAd = YES;
        adInScope.authorWxid = @"wxid_untagged";
        ASSERT_TRUE([WCHMomentsRuleEngine evaluateSnapshot:adInScope withConfig:cfg].shouldFilter,
                    "Ads must still be blocked in SelectedOnly scope");

        // 13. Export / Import JSON round-trip (including scope settings)
        NSString *exported = [cfg exportConfigJSON];
        ASSERT_TRUE([exported rangeOfString:@"某营销公众号"].location != NSNotFound,
                    "Exported JSON should contain source rules");
        ASSERT_TRUE([exported rangeOfString:@"微商标签"].location != NSNotFound,
                    "Exported JSON should contain targetContactTags");
        NSError *err = nil;
        ASSERT_TRUE([cfg importConfigJSON:exported error:&err] && !err,
                    "JSON import should succeed");
        ASSERT_TRUE(cfg.momentsFilterScopeMode == WCHMomentsFilterScopeSelectedOnly,
                    "Imported scope mode should stay SelectedOnly");

        [[NSFileManager defaultManager] removeItemAtPath:tmpCfg error:nil];
        printf("ALL 17 RULE ENGINE & CONFIG TESTS PASSED!\n");
        return 0;
    }
}
