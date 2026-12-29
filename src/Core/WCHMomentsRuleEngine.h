#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class WCHConfigManager;

@interface WCHMomentSnapshot : NSObject
@property (nonatomic, copy, nullable) NSString *tid;
@property (nonatomic, copy, nullable) NSString *authorWxid;
@property (nonatomic, copy, nullable) NSString *authorNickname;
@property (nonatomic, copy, nullable) NSString *authorRemark;
@property (nonatomic, copy, nullable) NSArray<NSString *> *authorTags;

@property (nonatomic, assign) BOOL isMine;
@property (nonatomic, assign) BOOL isSeparatorOrPlaceholder;
@property (nonatomic, assign) BOOL isAd;
@property (nonatomic, assign) BOOL isWeiShang;

// Post & forwarded text fields
@property (nonatomic, copy, nullable) NSString *contentDesc;
@property (nonatomic, copy, nullable) NSString *linkTitle;
@property (nonatomic, copy, nullable) NSString *linkDesc;
@property (nonatomic, copy, nullable) NSString *linkDigest;
@property (nonatomic, copy, nullable) NSString *finderDesc;

// Forward source identifiers (Official Account / Finder / App / MiniProgram / URL)
@property (nonatomic, copy) NSArray<NSString *> *sourceCandidates;
@property (nonatomic, copy) NSArray<NSString *> *urlCandidates;
@property (nonatomic, copy, nullable) NSString *primarySourceLabel;
@end

@interface WCHFilterDecision : NSObject
@property (nonatomic, assign) BOOL shouldFilter;
@property (nonatomic, assign) BOOL isAdMatch;
@property (nonatomic, copy, nullable) NSString *reason;
@property (nonatomic, copy, nullable) NSString *matchedRule;
@end

@interface WCHMomentsRuleEngine : NSObject

/// Extracts a normalized snapshot from a WeChat `WCDataItem`.
+ (WCHMomentSnapshot *)snapshotFromDataItem:(id)dataItem;

/// Evaluates a snapshot against the current config rules.
+ (WCHFilterDecision *)evaluateSnapshot:(WCHMomentSnapshot *)snapshot
                             withConfig:(WCHConfigManager *)config;

/// Matches a single text against a rule (`/.../` regex, `=exact`, or case-insensitive contains).
+ (BOOL)text:(NSString *)text matchesRule:(NSString *)rule;

@end

NS_ASSUME_NONNULL_END
