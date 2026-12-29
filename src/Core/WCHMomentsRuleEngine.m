#import "WCHMomentsRuleEngine.h"
#import "WCHConfigManager.h"
#import "../Common/WCHRuntimeUtils.h"
#import "../Common/WCHWeChatHeaders.h"

@implementation WCHMomentSnapshot
@end

@implementation WCHFilterDecision
@end

static NSString *WCHNonEmptyString(id obj) {
    if (![obj isKindOfClass:[NSString class]]) return nil;
    NSString *s = (NSString *)obj;
    return s.length > 0 ? s : nil;
}

static void WCHAddUnique(NSMutableArray<NSString *> *arr, id val) {
    NSString *s = WCHNonEmptyString(val);
    if (s && ![arr containsObject:s]) {
        [arr addObject:s];
    }
}

@implementation WCHMomentsRuleEngine

+ (WCHMomentSnapshot *)snapshotFromDataItem:(id)dataItem {
    WCHMomentSnapshot *snap = [[WCHMomentSnapshot alloc] init];
    if (!dataItem) return snap;

    WCDataItem *item = (WCDataItem *)dataItem;

    if ([item respondsToSelector:@selector(tid)]) snap.tid = WCHNonEmptyString(item.tid);
    if ([item respondsToSelector:@selector(username)]) snap.authorWxid = WCHNonEmptyString(item.username);
    if ([item respondsToSelector:@selector(nickname)]) snap.authorNickname = WCHNonEmptyString(item.nickname);

    // Resolve contact remark/display name and contact tags/groups for scope & whitelist matching
    if (snap.authorWxid.length > 0) {
        CContact *contact = nil;
        id contactMgr = WCHGetService(@"CContactMgr");
        if (contactMgr && [contactMgr respondsToSelector:@selector(getContactByName:)]) {
            contact = [contactMgr getContactByName:snap.authorWxid];
            if (contact) {
                if ([contact respondsToSelector:@selector(m_nsRemark)]) {
                    snap.authorRemark = WCHNonEmptyString(contact.m_nsRemark);
                }
                if (snap.authorNickname.length == 0 && [contact respondsToSelector:@selector(m_nsNickName)]) {
                    snap.authorNickname = WCHNonEmptyString(contact.m_nsNickName);
                }
            }
        }

        // Contact Tags (通讯录标签)
        NSMutableArray<NSString *> *tags = [NSMutableArray array];
        ContactTagMgr *tagMgr = WCHGetService(@"ContactTagMgr");
        if (tagMgr && contact) {
            if ([tagMgr respondsToSelector:@selector(getLabelsNameForContact:)]) {
                NSArray *names = [tagMgr getLabelsNameForContact:contact];
                if ([names isKindOfClass:[NSArray class]]) {
                    for (id n in names) WCHAddUnique(tags, n);
                }
            }
            if (tags.count == 0 &&
                [contact respondsToSelector:@selector(getLabelIDList)] &&
                [tagMgr respondsToSelector:@selector(arrIdListToTagNames:)]) {
                NSArray *idList = [contact getLabelIDList];
                if ([idList isKindOfClass:[NSArray class]] && idList.count > 0) {
                    NSArray *names = [tagMgr arrIdListToTagNames:idList];
                    if ([names isKindOfClass:[NSArray class]]) {
                        for (id n in names) WCHAddUnique(tags, n);
                    }
                }
            }
        }
        snap.authorTags = [tags copy];
    }

    // Ownership & special timeline items
    BOOL mine = NO;
    if ([item respondsToSelector:@selector(isMine)]) {
        mine = [item isMine];
    }
    if (!mine && snap.authorWxid.length > 0) {
        NSString *selfUser = WCHCurrentUserName();
        if (selfUser.length > 0 && [snap.authorWxid isEqualToString:selfUser]) {
            mine = YES;
        }
    }
    snap.isMine = mine;

    BOOL isSep = NO;
    if ([item respondsToSelector:@selector(isNewDataSeparator)] && item.isNewDataSeparator) isSep = YES;
    if ([item respondsToSelector:@selector(isEarlierContentTipsItem)] && item.isEarlierContentTipsItem) isSep = YES;
    snap.isSeparatorOrPlaceholder = isSep;

    // Ad detection
    BOOL ad = NO;
    if ([item respondsToSelector:@selector(isAd)] && [item isAd]) ad = YES;
    if (!ad && [item respondsToSelector:@selector(advertiseInfo)] && item.advertiseInfo != nil) ad = YES;
    if (!ad && [item respondsToSelector:@selector(atFriendAdvertiseInfo)] && item.atFriendAdvertiseInfo != nil) ad = YES;
    snap.isAd = ad;

    if ([item respondsToSelector:@selector(isWeiShang)]) {
        snap.isWeiShang = item.isWeiShang;
    }

    // Post text
    if ([item respondsToSelector:@selector(contentDesc)]) {
        snap.contentDesc = WCHNonEmptyString(item.contentDesc);
    }

    NSMutableArray<NSString *> *sources = [NSMutableArray array];
    NSMutableArray<NSString *> *urls = [NSMutableArray array];

    // Official Account & Brand source fields on WCDataItem
    if ([item respondsToSelector:@selector(sourceNickName)]) {
        WCHAddUnique(sources, item.sourceNickName);
    }
    if ([item respondsToSelector:@selector(sourceUserName)]) {
        WCHAddUnique(sources, item.sourceUserName);
    }
    if ([item respondsToSelector:@selector(publicUserName)]) {
        WCHAddUnique(sources, item.publicUserName);
    }
    if ([item respondsToSelector:@selector(getBrandSourceLabelText)]) {
        WCHAddUnique(sources, [item getBrandSourceLabelText]);
    }

    // URLs on WCDataItem
    if ([item respondsToSelector:@selector(sourceUrl)]) WCHAddUnique(urls, item.sourceUrl);
    if ([item respondsToSelector:@selector(sourceUrl2)]) WCHAddUnique(urls, item.sourceUrl2);
    if ([item respondsToSelector:@selector(shareOriginUrl)]) WCHAddUnique(urls, item.shareOriginUrl);
    if ([item respondsToSelector:@selector(shareOpenUrl)]) WCHAddUnique(urls, item.shareOpenUrl);

    // Third-party App source
    if ([item respondsToSelector:@selector(appInfo)] && item.appInfo) {
        WCAppInfo *app = item.appInfo;
        if ([app respondsToSelector:@selector(appName)]) WCHAddUnique(sources, app.appName);
        if ([app respondsToSelector:@selector(appID)]) WCHAddUnique(sources, app.appID);
        if ([app respondsToSelector:@selector(fromUrl)]) WCHAddUnique(urls, app.fromUrl);
    }

    // MiniProgram source
    if ([item respondsToSelector:@selector(weappInfo)] && item.weappInfo) {
        WCWeAppInfo *weapp = item.weappInfo;
        if ([weapp respondsToSelector:@selector(appUserName)]) WCHAddUnique(sources, weapp.appUserName);
    }

    // Forwarded content object (links, official account articles, Finder videos)
    if ([item respondsToSelector:@selector(contentObj)] && item.contentObj) {
        WCContentItem *content = item.contentObj;
        if ([content respondsToSelector:@selector(title)]) snap.linkTitle = WCHNonEmptyString(content.title);
        if ([content respondsToSelector:@selector(desc)]) snap.linkDesc = WCHNonEmptyString(content.desc);
        if ([content respondsToSelector:@selector(linkUrl)]) WCHAddUnique(urls, content.linkUrl);
        if ([content respondsToSelector:@selector(linkUrl2)]) WCHAddUnique(urls, content.linkUrl2);
        if ([content respondsToSelector:@selector(nickname)]) WCHAddUnique(sources, content.nickname);
        if ([content respondsToSelector:@selector(username)]) WCHAddUnique(sources, content.username);

        if ([content respondsToSelector:@selector(appMsgShareInfo)] && content.appMsgShareInfo) {
            WCAppMsgShareInfo *mp = content.appMsgShareInfo;
            if ([mp respondsToSelector:@selector(digest)]) {
                snap.linkDigest = WCHNonEmptyString(mp.digest);
            }
        }

        if ([content respondsToSelector:@selector(finderShareToMomentsItem)] && content.finderShareToMomentsItem) {
            WCFinderShareToMomentsItem *finder = content.finderShareToMomentsItem;
            if ([finder respondsToSelector:@selector(nicknameForDisplay)]) WCHAddUnique(sources, [finder nicknameForDisplay]);
            if ([finder respondsToSelector:@selector(nickname)]) WCHAddUnique(sources, finder.nickname);
            if ([finder respondsToSelector:@selector(bizNickname)]) WCHAddUnique(sources, finder.bizNickname);
            if ([finder respondsToSelector:@selector(username)]) WCHAddUnique(sources, finder.username);
            if ([finder respondsToSelector:@selector(bizUsername)]) WCHAddUnique(sources, finder.bizUsername);
            if ([finder respondsToSelector:@selector(finderForwardSource)]) WCHAddUnique(sources, finder.finderForwardSource);
            if ([finder respondsToSelector:@selector(getTimelineDesc)]) {
                snap.finderDesc = WCHNonEmptyString([finder getTimelineDesc]);
            }
            if (snap.finderDesc.length == 0 && [finder respondsToSelector:@selector(desc)]) {
                snap.finderDesc = WCHNonEmptyString(finder.desc);
            }
        }

        if ([content respondsToSelector:@selector(finderShareItem)] && content.finderShareItem) {
            WCFinderShareItemContainer *container = content.finderShareItem;
            if ([container respondsToSelector:@selector(momentsSourceText)]) {
                WCHAddUnique(sources, [container momentsSourceText]);
            }
            if (snap.finderDesc.length == 0 && [container respondsToSelector:@selector(momentsDesc)]) {
                snap.finderDesc = WCHNonEmptyString([container momentsDesc]);
            }
        }
    }

    // Extract hostnames from URLs so domain-based source rules also work cleanly
    for (NSString *urlStr in [urls copy]) {
        NSURL *u = [NSURL URLWithString:urlStr];
        if (u.host.length > 0) {
            WCHAddUnique(sources, u.host);
        }
    }

    snap.sourceCandidates = [sources copy];
    snap.urlCandidates = [urls copy];
    snap.primarySourceLabel = sources.firstObject;
    return snap;
}

+ (BOOL)text:(NSString *)text matchesRule:(NSString *)rule {
    if (text.length == 0 || rule.length == 0) return NO;

    // Regex rule: /pattern/
    if (rule.length >= 2 && [rule hasPrefix:@"/"] && [rule hasSuffix:@"/"]) {
        NSString *pattern = [rule substringWithRange:NSMakeRange(1, rule.length - 2)];
        if (pattern.length == 0) return NO;
        NSError *err = nil;
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                               options:NSRegularExpressionCaseInsensitive
                                                                                 error:&err];
        if (err || !regex) return NO;
        return [regex firstMatchInString:text options:0 range:NSMakeRange(0, text.length)] != nil;
    }

    // Exact match rule: =value
    if (rule.length >= 2 && [rule hasPrefix:@"="]) {
        NSString *exact = [rule substringFromIndex:1];
        return [text caseInsensitiveCompare:exact] == NSOrderedSame;
    }

    // Default: case-insensitive substring match
    return [text rangeOfString:rule options:NSCaseInsensitiveSearch].location != NSNotFound;
}

+ (BOOL)isAuthorWhitelisted:(WCHMomentSnapshot *)snap config:(WCHConfigManager *)config {
    NSArray<NSString *> *whitelist = [config whitelistedAuthors];
    if (whitelist.count == 0) return NO;

    NSArray<NSString *> *identities = @[
        snap.authorWxid ?: @"",
        snap.authorNickname ?: @"",
        snap.authorRemark ?: @""
    ];
    for (NSString *rule in whitelist) {
        for (NSString *ident in identities) {
            if (ident.length > 0 && [self text:ident matchesRule:rule]) {
                return YES;
            }
        }
    }
    return NO;
}

+ (BOOL)isAuthorInSelectedScope:(WCHMomentSnapshot *)snap config:(WCHConfigManager *)config {
    // 1. Match Contact Tags (通讯录标签)
    NSArray<NSString *> *targetTags = [config targetContactTags];
    if (targetTags.count > 0 && snap.authorTags.count > 0) {
        for (NSString *targetTag in targetTags) {
            for (NSString *authorTag in snap.authorTags) {
                if ([authorTag caseInsensitiveCompare:targetTag] == NSOrderedSame) {
                    return YES;
                }
            }
        }
    }

    // 2. Match individually specified users (指定用户: wxid / 昵称 / 备注)
    NSArray<NSString *> *targetUsers = [config targetUsers];
    if (targetUsers.count > 0) {
        NSArray<NSString *> *identities = @[
            snap.authorWxid ?: @"",
            snap.authorNickname ?: @"",
            snap.authorRemark ?: @""
        ];
        for (NSString *rule in targetUsers) {
            for (NSString *ident in identities) {
                if (ident.length > 0 && [self text:ident matchesRule:rule]) {
                    return YES;
                }
            }
        }
    }

    return NO;
}

+ (WCHFilterDecision *)evaluateSnapshot:(WCHMomentSnapshot *)snapshot
                             withConfig:(WCHConfigManager *)config {
    WCHFilterDecision *decision = [[WCHFilterDecision alloc] init];
    if (!snapshot || !config) return decision;

    // Never hide timeline structural separators
    if (snapshot.isSeparatorOrPlaceholder) {
        return decision;
    }

    // 1. Ad blocking takes priority
    if (config.blockMomentsAdsEnabled && snapshot.isAd) {
        decision.shouldFilter = YES;
        decision.isAdMatch = YES;
        decision.reason = @"广告拦截";
        return decision;
    }

    // 2. Marketing content filtering
    if (!config.filterMomentsMarketingEnabled) {
        return decision;
    }

    // Never hide user's own posts or whitelisted friends
    if (snapshot.isMine || [self isAuthorWhitelisted:snapshot config:config]) {
        return decision;
    }

    // Scope gate: if configured to "Selected Users/Tags/Groups Only", skip authors outside scope
    if (config.momentsFilterScopeMode == WCHMomentsFilterScopeSelectedOnly) {
        if (![self isAuthorInSelectedScope:snapshot config:config]) {
            return decision;
        }
    }

    // 2a. Optional WeChat built-in WeiShang flag
    if (config.filterWeiShangEnabled && snapshot.isWeiShang) {
        decision.shouldFilter = YES;
        decision.reason = @"微商动态标记";
        return decision;
    }

    // 2b. Forward source matching (Official Account name / gh_id / Finder / App / Domain)
    NSArray<NSString *> *sourceRules = [config sourceRules];
    if (sourceRules.count > 0 && (snapshot.sourceCandidates.count > 0 || snapshot.urlCandidates.count > 0)) {
        for (NSString *rule in sourceRules) {
            for (NSString *src in snapshot.sourceCandidates) {
                if ([self text:src matchesRule:rule]) {
                    decision.shouldFilter = YES;
                    decision.matchedRule = rule;
                    decision.reason = [NSString stringWithFormat:@"转发来源: %@", src];
                    return decision;
                }
            }
            for (NSString *url in snapshot.urlCandidates) {
                if ([self text:url matchesRule:rule]) {
                    decision.shouldFilter = YES;
                    decision.matchedRule = rule;
                    decision.reason = [NSString stringWithFormat:@"转发链接: %@", rule];
                    return decision;
                }
            }
        }
    }

    // 2c. Custom keyword matching across post text, forwarded title/desc/digest, Finder caption
    NSArray<NSString *> *keywordRules = [config keywordRules];
    if (keywordRules.count > 0) {
        NSMutableArray<NSString *> *textCorpus = [NSMutableArray array];
        if (snapshot.contentDesc.length > 0) [textCorpus addObject:snapshot.contentDesc];
        if (snapshot.linkTitle.length > 0) [textCorpus addObject:snapshot.linkTitle];
        if (snapshot.linkDesc.length > 0) [textCorpus addObject:snapshot.linkDesc];
        if (snapshot.linkDigest.length > 0) [textCorpus addObject:snapshot.linkDigest];
        if (snapshot.finderDesc.length > 0) [textCorpus addObject:snapshot.finderDesc];

        for (NSString *rule in keywordRules) {
            for (NSString *text in textCorpus) {
                if ([self text:text matchesRule:rule]) {
                    decision.shouldFilter = YES;
                    decision.matchedRule = rule;
                    decision.reason = [NSString stringWithFormat:@"关键词: %@", rule];
                    return decision;
                }
            }
        }
    }

    return decision;
}

@end
