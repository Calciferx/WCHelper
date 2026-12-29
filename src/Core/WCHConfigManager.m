#import "WCHConfigManager.h"
#import "../Common/WCHRuntimeUtils.h"

NSNotificationName const WCHConfigDidChangeNotification = @"WCHConfigDidChangeNotification";
NSNotificationName const WCHMomentsRulesDidChangeNotification = @"WCHMomentsRulesDidChangeNotification";

static NSString *gCustomConfigPath = nil;

@implementation WCHFilterRecord
@end

@interface WCHConfigManager ()
@property (nonatomic, strong) NSLock *lock;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableKeywordRules;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableSourceRules;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableWhitelist;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableTargetTags;
@property (nonatomic, strong) NSMutableArray<NSString *> *mutableTargetUsers;
@property (nonatomic, strong) NSMutableArray<WCHFilterRecord *> *mutableRecords;
@property (nonatomic, strong) NSMutableSet<NSString *> *recordedTids;
@property (nonatomic, assign) NSUInteger adCount;
@property (nonatomic, assign) NSUInteger marketingCount;
@end

@implementation WCHConfigManager

@synthesize antiRevokeEnabled = _antiRevokeEnabled;
@synthesize antiRevokeSelfEnabled = _antiRevokeSelfEnabled;
@synthesize hideTypingStatusEnabled = _hideTypingStatusEnabled;
@synthesize ipadModeEnabled = _ipadModeEnabled;
@synthesize blockMomentsAdsEnabled = _blockMomentsAdsEnabled;
@synthesize filterMomentsMarketingEnabled = _filterMomentsMarketingEnabled;
@synthesize filterWeiShangEnabled = _filterWeiShangEnabled;
@synthesize momentsFilterScopeMode = _momentsFilterScopeMode;

+ (void)setCustomConfigFilePath:(NSString *)path {
    gCustomConfigPath = [path copy];
}

+ (instancetype)shared {
    static WCHConfigManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[WCHConfigManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lock = [[NSLock alloc] init];
        _antiRevokeEnabled = YES;
        _antiRevokeSelfEnabled = NO;
        _hideTypingStatusEnabled = YES;
        NSString *bid = [[NSBundle mainBundle] bundleIdentifier];
        _ipadModeEnabled = (bid.length > 0 && ![bid isEqualToString:@"com.tencent.xin"]);
        _blockMomentsAdsEnabled = YES;
        _filterMomentsMarketingEnabled = YES;
        _filterWeiShangEnabled = NO;
        _momentsFilterScopeMode = WCHMomentsFilterScopeAll;
        _mutableKeywordRules = [NSMutableArray array];
        _mutableSourceRules = [NSMutableArray array];
        _mutableWhitelist = [NSMutableArray array];
        _mutableTargetTags = [NSMutableArray array];
        _mutableTargetUsers = [NSMutableArray array];
        _mutableRecords = [NSMutableArray array];
        _recordedTids = [NSMutableSet set];
        [self loadFromDisk];
    }
    return self;
}

- (NSString *)configFilePath {
    if (gCustomConfigPath.length > 0) {
        return gCustomConfigPath;
    }
    NSArray<NSString *> *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *dir = [(docs.firstObject ?: NSTemporaryDirectory()) stringByAppendingPathComponent:@"WCHelper"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"config.json"];
}

- (void)loadFromDisk {
    NSData *data = [NSData dataWithContentsOfFile:[self configFilePath]];
    if (!data.length) return;

    NSError *err = nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
    if (![obj isKindOfClass:[NSDictionary class]]) {
        WCHLog(@"Failed to parse config.json: %@", err);
        return;
    }
    [self applyDictionary:(NSDictionary *)obj];
}

- (void)applyDictionary:(NSDictionary *)dict {
    if ([dict[@"antiRevokeEnabled"] isKindOfClass:[NSNumber class]]) {
        _antiRevokeEnabled = [dict[@"antiRevokeEnabled"] boolValue];
    }
    if ([dict[@"antiRevokeSelfEnabled"] isKindOfClass:[NSNumber class]]) {
        _antiRevokeSelfEnabled = [dict[@"antiRevokeSelfEnabled"] boolValue];
    }
    if ([dict[@"hideTypingStatusEnabled"] isKindOfClass:[NSNumber class]]) {
        _hideTypingStatusEnabled = [dict[@"hideTypingStatusEnabled"] boolValue];
    }
    if ([dict[@"ipadModeEnabled"] isKindOfClass:[NSNumber class]]) {
        _ipadModeEnabled = [dict[@"ipadModeEnabled"] boolValue];
    }
    if ([dict[@"blockMomentsAdsEnabled"] isKindOfClass:[NSNumber class]]) {
        _blockMomentsAdsEnabled = [dict[@"blockMomentsAdsEnabled"] boolValue];
    }
    if ([dict[@"filterMomentsMarketingEnabled"] isKindOfClass:[NSNumber class]]) {
        _filterMomentsMarketingEnabled = [dict[@"filterMomentsMarketingEnabled"] boolValue];
    }
    if ([dict[@"filterWeiShangEnabled"] isKindOfClass:[NSNumber class]]) {
        _filterWeiShangEnabled = [dict[@"filterWeiShangEnabled"] boolValue];
    }
    if ([dict[@"momentsFilterScopeMode"] isKindOfClass:[NSNumber class]]) {
        NSInteger mode = [dict[@"momentsFilterScopeMode"] integerValue];
        _momentsFilterScopeMode = (mode == WCHMomentsFilterScopeSelectedOnly)
            ? WCHMomentsFilterScopeSelectedOnly
            : WCHMomentsFilterScopeAll;
    }
    if ([dict[@"keywordRules"] isKindOfClass:[NSArray class]]) {
        [_mutableKeywordRules removeAllObjects];
        for (id item in dict[@"keywordRules"]) {
            if ([item isKindOfClass:[NSString class]]) {
                NSString *trimmed = [(NSString *)item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (trimmed.length > 0 && ![_mutableKeywordRules containsObject:trimmed]) {
                    [_mutableKeywordRules addObject:trimmed];
                }
            }
        }
    }
    if ([dict[@"sourceRules"] isKindOfClass:[NSArray class]]) {
        [_mutableSourceRules removeAllObjects];
        for (id item in dict[@"sourceRules"]) {
            if ([item isKindOfClass:[NSString class]]) {
                NSString *trimmed = [(NSString *)item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (trimmed.length > 0 && ![_mutableSourceRules containsObject:trimmed]) {
                    [_mutableSourceRules addObject:trimmed];
                }
            }
        }
    }
    if ([dict[@"whitelistedAuthors"] isKindOfClass:[NSArray class]]) {
        [_mutableWhitelist removeAllObjects];
        for (id item in dict[@"whitelistedAuthors"]) {
            if ([item isKindOfClass:[NSString class]]) {
                NSString *trimmed = [(NSString *)item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (trimmed.length > 0 && ![_mutableWhitelist containsObject:trimmed]) {
                    [_mutableWhitelist addObject:trimmed];
                }
            }
        }
    }
    if ([dict[@"targetContactTags"] isKindOfClass:[NSArray class]]) {
        [_mutableTargetTags removeAllObjects];
        for (id item in dict[@"targetContactTags"]) {
            if ([item isKindOfClass:[NSString class]]) {
                NSString *trimmed = [(NSString *)item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (trimmed.length > 0 && ![_mutableTargetTags containsObject:trimmed]) {
                    [_mutableTargetTags addObject:trimmed];
                }
            }
        }
    }
    if ([dict[@"targetUsers"] isKindOfClass:[NSArray class]]) {
        [_mutableTargetUsers removeAllObjects];
        for (id item in dict[@"targetUsers"]) {
            if ([item isKindOfClass:[NSString class]]) {
                NSString *trimmed = [(NSString *)item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (trimmed.length > 0 && ![_mutableTargetUsers containsObject:trimmed]) {
                    [_mutableTargetUsers addObject:trimmed];
                }
            }
        }
    }
}

- (NSDictionary *)serializeDictionaryLocked {
    return @{
        @"version": @1,
        @"antiRevokeEnabled": @(_antiRevokeEnabled),
        @"antiRevokeSelfEnabled": @(_antiRevokeSelfEnabled),
        @"hideTypingStatusEnabled": @(_hideTypingStatusEnabled),
        @"ipadModeEnabled": @(_ipadModeEnabled),
        @"blockMomentsAdsEnabled": @(_blockMomentsAdsEnabled),
        @"filterMomentsMarketingEnabled": @(_filterMomentsMarketingEnabled),
        @"filterWeiShangEnabled": @(_filterWeiShangEnabled),
        @"momentsFilterScopeMode": @(_momentsFilterScopeMode),
        @"keywordRules": [_mutableKeywordRules copy],
        @"sourceRules": [_mutableSourceRules copy],
        @"whitelistedAuthors": [_mutableWhitelist copy],
        @"targetContactTags": [_mutableTargetTags copy],
        @"targetUsers": [_mutableTargetUsers copy],
    };
}

- (void)save {
    [self.lock lock];
    NSDictionary *dict = [self serializeDictionaryLocked];
    [self.lock unlock];

    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:NSJSONWritingPrettyPrinted error:&err];
    if (data) {
        [data writeToFile:[self configFilePath] atomically:YES];
    } else {
        WCHLog(@"Failed to encode config.json: %@", err);
    }
}

- (void)notifyChange:(BOOL)momentsChanged {
    [[NSNotificationCenter defaultCenter] postNotificationName:WCHConfigDidChangeNotification object:self];
    if (momentsChanged) {
        [[NSNotificationCenter defaultCenter] postNotificationName:WCHMomentsRulesDidChangeNotification object:self];
    }
}

#pragma mark - Toggle Setters

- (BOOL)antiRevokeEnabled {
    [self.lock lock];
    BOOL v = _antiRevokeEnabled;
    [self.lock unlock];
    return v;
}

- (void)setAntiRevokeEnabled:(BOOL)val {
    [self.lock lock];
    _antiRevokeEnabled = val;
    [self.lock unlock];
    [self save];
    [self notifyChange:NO];
}

- (BOOL)antiRevokeSelfEnabled {
    [self.lock lock];
    BOOL v = _antiRevokeSelfEnabled;
    [self.lock unlock];
    return v;
}

- (void)setAntiRevokeSelfEnabled:(BOOL)val {
    [self.lock lock];
    _antiRevokeSelfEnabled = val;
    [self.lock unlock];
    [self save];
    [self notifyChange:NO];
}

- (BOOL)hideTypingStatusEnabled {
    [self.lock lock];
    BOOL v = _hideTypingStatusEnabled;
    [self.lock unlock];
    return v;
}

- (void)setHideTypingStatusEnabled:(BOOL)val {
    [self.lock lock];
    _hideTypingStatusEnabled = val;
    [self.lock unlock];
    [self save];
    [self notifyChange:NO];
}

- (BOOL)ipadModeEnabled {
    [self.lock lock];
    BOOL v = _ipadModeEnabled;
    [self.lock unlock];
    return v;
}

- (void)setIpadModeEnabled:(BOOL)val {
    [self.lock lock];
    _ipadModeEnabled = val;
    [self.lock unlock];
    [self save];
    [self notifyChange:NO];
}

- (BOOL)blockMomentsAdsEnabled {
    [self.lock lock];
    BOOL v = _blockMomentsAdsEnabled;
    [self.lock unlock];
    return v;
}

- (void)setBlockMomentsAdsEnabled:(BOOL)val {
    [self.lock lock];
    _blockMomentsAdsEnabled = val;
    [self.lock unlock];
    [self save];
    [self notifyChange:YES];
}

- (BOOL)filterMomentsMarketingEnabled {
    [self.lock lock];
    BOOL v = _filterMomentsMarketingEnabled;
    [self.lock unlock];
    return v;
}

- (void)setFilterMomentsMarketingEnabled:(BOOL)val {
    [self.lock lock];
    _filterMomentsMarketingEnabled = val;
    [self.lock unlock];
    [self save];
    [self notifyChange:YES];
}

- (BOOL)filterWeiShangEnabled {
    [self.lock lock];
    BOOL v = _filterWeiShangEnabled;
    [self.lock unlock];
    return v;
}

- (void)setFilterWeiShangEnabled:(BOOL)val {
    [self.lock lock];
    _filterWeiShangEnabled = val;
    [self.lock unlock];
    [self save];
    [self notifyChange:YES];
}

- (WCHMomentsFilterScopeMode)momentsFilterScopeMode {
    [self.lock lock];
    WCHMomentsFilterScopeMode m = _momentsFilterScopeMode;
    [self.lock unlock];
    return m;
}

- (void)setMomentsFilterScopeMode:(WCHMomentsFilterScopeMode)mode {
    [self.lock lock];
    _momentsFilterScopeMode = mode;
    [self.lock unlock];
    [self save];
    [self notifyChange:YES];
}

#pragma mark - Rule Lists

- (NSArray<NSString *> *)keywordRules {
    [self.lock lock];
    NSArray<NSString *> *copy = [_mutableKeywordRules copy];
    [self.lock unlock];
    return copy;
}

- (NSArray<NSString *> *)sourceRules {
    [self.lock lock];
    NSArray<NSString *> *copy = [_mutableSourceRules copy];
    [self.lock unlock];
    return copy;
}

- (NSArray<NSString *> *)whitelistedAuthors {
    [self.lock lock];
    NSArray<NSString *> *copy = [_mutableWhitelist copy];
    [self.lock unlock];
    return copy;
}

- (NSArray<NSString *> *)targetContactTags {
    [self.lock lock];
    NSArray<NSString *> *copy = [_mutableTargetTags copy];
    [self.lock unlock];
    return copy;
}

- (NSArray<NSString *> *)targetUsers {
    [self.lock lock];
    NSArray<NSString *> *copy = [_mutableTargetUsers copy];
    [self.lock unlock];
    return copy;
}

- (void)addKeywordRule:(NSString *)rule {
    NSString *trimmed = [rule stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    [self.lock lock];
    BOOL added = NO;
    if (![_mutableKeywordRules containsObject:trimmed]) {
        [_mutableKeywordRules addObject:trimmed];
        added = YES;
    }
    [self.lock unlock];
    if (added) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)removeKeywordRuleAtIndex:(NSUInteger)index {
    [self.lock lock];
    BOOL removed = NO;
    if (index < _mutableKeywordRules.count) {
        [_mutableKeywordRules removeObjectAtIndex:index];
        removed = YES;
    }
    [self.lock unlock];
    if (removed) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)addSourceRule:(NSString *)rule {
    NSString *trimmed = [rule stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    [self.lock lock];
    BOOL added = NO;
    if (![_mutableSourceRules containsObject:trimmed]) {
        [_mutableSourceRules addObject:trimmed];
        added = YES;
    }
    [self.lock unlock];
    if (added) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)removeSourceRuleAtIndex:(NSUInteger)index {
    [self.lock lock];
    BOOL removed = NO;
    if (index < _mutableSourceRules.count) {
        [_mutableSourceRules removeObjectAtIndex:index];
        removed = YES;
    }
    [self.lock unlock];
    if (removed) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)addWhitelistedAuthor:(NSString *)author {
    NSString *trimmed = [author stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    [self.lock lock];
    BOOL added = NO;
    if (![_mutableWhitelist containsObject:trimmed]) {
        [_mutableWhitelist addObject:trimmed];
        added = YES;
    }
    [self.lock unlock];
    if (added) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)removeWhitelistedAuthorAtIndex:(NSUInteger)index {
    [self.lock lock];
    BOOL removed = NO;
    if (index < _mutableWhitelist.count) {
        [_mutableWhitelist removeObjectAtIndex:index];
        removed = YES;
    }
    [self.lock unlock];
    if (removed) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)toggleTargetContactTag:(NSString *)tagName {
    NSString *trimmed = [tagName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    [self.lock lock];
    if ([_mutableTargetTags containsObject:trimmed]) {
        [_mutableTargetTags removeObject:trimmed];
    } else {
        [_mutableTargetTags addObject:trimmed];
    }
    [self.lock unlock];
    [self save];
    [self notifyChange:YES];
}

- (void)addTargetContactTag:(NSString *)tagName {
    NSString *trimmed = [tagName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    [self.lock lock];
    BOOL added = NO;
    if (![_mutableTargetTags containsObject:trimmed]) {
        [_mutableTargetTags addObject:trimmed];
        added = YES;
    }
    [self.lock unlock];
    if (added) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)removeTargetContactTag:(NSString *)tagName {
    [self.lock lock];
    BOOL removed = [_mutableTargetTags containsObject:tagName];
    if (removed) {
        [_mutableTargetTags removeObject:tagName];
    }
    [self.lock unlock];
    if (removed) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)addTargetUser:(NSString *)user {
    NSString *trimmed = [user stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    [self.lock lock];
    BOOL added = NO;
    if (![_mutableTargetUsers containsObject:trimmed]) {
        [_mutableTargetUsers addObject:trimmed];
        added = YES;
    }
    [self.lock unlock];
    if (added) {
        [self save];
        [self notifyChange:YES];
    }
}

- (void)removeTargetUserAtIndex:(NSUInteger)index {
    [self.lock lock];
    BOOL removed = NO;
    if (index < _mutableTargetUsers.count) {
        [_mutableTargetUsers removeObjectAtIndex:index];
        removed = YES;
    }
    [self.lock unlock];
    if (removed) {
        [self save];
        [self notifyChange:YES];
    }
}

#pragma mark - Hit Records

- (void)recordFilteredItem:(WCHFilterRecord *)record {
    if (!record) return;
    [self.lock lock];
    NSString *key = record.tid.length > 0 ? record.tid : [NSString stringWithFormat:@"%@-%@", record.authorWxid ?: @"", record.preview ?: @""];
    if (![_recordedTids containsObject:key]) {
        [_recordedTids addObject:key];
        [_mutableRecords insertObject:record atIndex:0];
        if (![record.reason hasPrefix:@"广告"]) {
            _marketingCount++;
        }
        while (_mutableRecords.count > 100) {
            WCHFilterRecord *dropped = _mutableRecords.lastObject;
            [_mutableRecords removeLastObject];
            if (dropped.tid.length > 0) {
                [_recordedTids removeObject:dropped.tid];
            }
        }
    }
    [self.lock unlock];
}

- (NSArray<WCHFilterRecord *> *)recentFilterRecords {
    [self.lock lock];
    NSArray<WCHFilterRecord *> *copy = [_mutableRecords copy];
    [self.lock unlock];
    return copy;
}

- (NSUInteger)blockedAdCount {
    [self.lock lock];
    NSUInteger c = _adCount;
    [self.lock unlock];
    return c;
}

- (NSUInteger)filteredMarketingCount {
    [self.lock lock];
    NSUInteger c = _marketingCount;
    [self.lock unlock];
    return c;
}

- (void)incrementBlockedAdCount {
    [self.lock lock];
    _adCount++;
    [self.lock unlock];
}

- (void)clearFilterRecords {
    [self.lock lock];
    [_mutableRecords removeAllObjects];
    [_recordedTids removeAllObjects];
    _adCount = 0;
    _marketingCount = 0;
    [self.lock unlock];
}

#pragma mark - JSON Export / Import

- (NSString *)exportConfigJSON {
    [self.lock lock];
    NSDictionary *dict = [self serializeDictionaryLocked];
    [self.lock unlock];

    NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:NSJSONWritingPrettyPrinted error:nil];
    if (!data) return @"{}";
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
}

- (BOOL)importConfigJSON:(NSString *)jsonString error:(NSError **)error {
    if (jsonString.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"WCHelper" code:1 userInfo:@{NSLocalizedDescriptionKey: @"配置内容为空"}];
        }
        return NO;
    }
    NSData *data = [jsonString dataUsingEncoding:NSUTF8StringEncoding];
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (![obj isKindOfClass:[NSDictionary class]]) {
        if (error && !*error) {
            *error = [NSError errorWithDomain:@"WCHelper" code:2 userInfo:@{NSLocalizedDescriptionKey: @"JSON 格式不正确"}];
        }
        return NO;
    }
    [self.lock lock];
    [self applyDictionary:(NSDictionary *)obj];
    [self.lock unlock];
    [self save];
    [self notifyChange:YES];
    return YES;
}

@end
