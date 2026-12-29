#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const WCHConfigDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const WCHMomentsRulesDidChangeNotification;

typedef NS_ENUM(NSInteger, WCHMomentsFilterScopeMode) {
    WCHMomentsFilterScopeAll = 0,
    WCHMomentsFilterScopeSelectedOnly = 1,
};

@interface WCHFilterRecord : NSObject
@property (nonatomic, copy) NSString *tid;
@property (nonatomic, copy) NSString *authorName;
@property (nonatomic, copy) NSString *authorWxid;
@property (nonatomic, copy) NSString *reason;
@property (nonatomic, copy) NSString *sourceLabel;
@property (nonatomic, copy) NSString *preview;
@property (nonatomic, strong) NSDate *timestamp;
@end

@interface WCHConfigManager : NSObject

+ (instancetype)shared;

// Feature toggles
@property (nonatomic, assign) BOOL antiRevokeEnabled;
@property (nonatomic, assign) BOOL antiRevokeSelfEnabled;
@property (nonatomic, assign) BOOL hideTypingStatusEnabled;
@property (nonatomic, assign) BOOL ipadModeEnabled;
@property (nonatomic, assign) BOOL blockMomentsAdsEnabled;
@property (nonatomic, assign) BOOL filterMomentsMarketingEnabled;
@property (nonatomic, assign) BOOL filterWeiShangEnabled;
@property (nonatomic, assign) WCHMomentsFilterScopeMode momentsFilterScopeMode;

// Rules (thread-safe snapshots)
- (NSArray<NSString *> *)keywordRules;
- (NSArray<NSString *> *)sourceRules;
- (NSArray<NSString *> *)whitelistedAuthors;
- (NSArray<NSString *> *)targetContactTags;
- (NSArray<NSString *> *)targetUsers;

- (void)addKeywordRule:(NSString *)rule;
- (void)removeKeywordRuleAtIndex:(NSUInteger)index;

- (void)addSourceRule:(NSString *)rule;
- (void)removeSourceRuleAtIndex:(NSUInteger)index;

- (void)addWhitelistedAuthor:(NSString *)author;
- (void)removeWhitelistedAuthorAtIndex:(NSUInteger)index;

- (void)toggleTargetContactTag:(NSString *)tagName;
- (void)addTargetContactTag:(NSString *)tagName;
- (void)removeTargetContactTag:(NSString *)tagName;

- (void)addTargetUser:(NSString *)user;
- (void)removeTargetUserAtIndex:(NSUInteger)index;

// Hit history (latest 100 unique filtered items)
- (void)recordFilteredItem:(WCHFilterRecord *)record;
- (NSArray<WCHFilterRecord *> *)recentFilterRecords;
- (NSUInteger)blockedAdCount;
- (NSUInteger)filteredMarketingCount;
- (void)incrementBlockedAdCount;
- (void)clearFilterRecords;

// Backup / Restore
- (NSString *)exportConfigJSON;
- (BOOL)importConfigJSON:(NSString *)jsonString error:(NSError * _Nullable * _Nullable)error;
- (void)save;

// Custom storage path (primarily for unit tests)
+ (void)setCustomConfigFilePath:(NSString * _Nullable)path;

@end

NS_ASSUME_NONNULL_END
