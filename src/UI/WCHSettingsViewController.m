#import "WCHSettingsViewController.h"
#import "../Common/WCHRuntimeUtils.h"
#import "../Common/WCHWeChatHeaders.h"
#import "../Core/WCHConfigManager.h"
#import "../Hooks/WCHMomentsFilterHook.h"

#pragma mark - Rule List Editor ViewController

typedef NS_ENUM(NSInteger, WCHRuleListMode) {
    WCHRuleListModeKeywords = 0,
    WCHRuleListModeSources = 1,
    WCHRuleListModeWhitelist = 2,
    WCHRuleListModeTargetUsers = 3,
};

@interface WCHRuleListViewController : UITableViewController
@property (nonatomic, assign) WCHRuleListMode mode;
- (instancetype)initWithMode:(WCHRuleListMode)mode;
@end

@implementation WCHRuleListViewController

- (instancetype)initWithMode:(WCHRuleListMode)mode {
    if (@available(iOS 13.0, *)) {
        self = [super initWithStyle:UITableViewStyleInsetGrouped];
    } else {
        self = [super initWithStyle:UITableViewStyleGrouped];
    }
    if (self) {
        _mode = mode;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    switch (self.mode) {
        case WCHRuleListModeKeywords:
            self.title = @"自定义关键词";
            break;
        case WCHRuleListModeSources:
            self.title = @"转发来源过滤";
            break;
        case WCHRuleListModeWhitelist:
            self.title = @"好友白名单";
            break;
        case WCHRuleListModeTargetUsers:
            self.title = @"指定生效好友";
            break;
    }
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self
                                                      action:@selector(onAddTapped)];
}

- (NSArray<NSString *> *)currentItems {
    WCHConfigManager *cfg = [WCHConfigManager shared];
    switch (self.mode) {
        case WCHRuleListModeKeywords: return [cfg keywordRules];
        case WCHRuleListModeSources:  return [cfg sourceRules];
        case WCHRuleListModeWhitelist: return [cfg whitelistedAuthors];
        case WCHRuleListModeTargetUsers: return [cfg targetUsers];
    }
}

- (void)onAddTapped {
    NSString *title = nil;
    NSString *message = nil;
    NSString *placeholder = nil;
    switch (self.mode) {
        case WCHRuleListModeKeywords:
            title = @"添加营销关键词";
            message = @"默认模糊匹配（不区分大小写）。\n支持正则：/领券|返利|清仓/\n支持精确：=全文内容\n可用逗号或分号一次添加多条。";
            placeholder = @"例如：微商, 拼团, /领券|返利/";
            break;
        case WCHRuleListModeSources:
            title = @"添加转发来源规则";
            message = @"可填写来源公众号名称、原始ID(gh_xxx)、视频号名、App名（如拼多多）或链接域名。\n支持 =精确匹配 或 /正则/。";
            placeholder = @"例如：某营销号, gh_xxxx, 拼多多";
            break;
        case WCHRuleListModeWhitelist:
            title = @"添加好友白名单";
            message = @"填写好友微信号(wxid)、昵称或备注名，白名单好友动态不触发营销过滤。";
            placeholder = @"例如：好友备注名 或 wxid_xxx";
            break;
        case WCHRuleListModeTargetUsers:
            title = @"添加指定生效好友";
            message = @"填写好友微信号(wxid)、昵称或备注名，在「仅对以下用户生效」模式下将对其应用营销过滤规则。";
            placeholder = @"例如：某代购备注名 或 wxid_xxx";
            break;
    }

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = placeholder;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *input = alert.textFields.firstObject.text ?: @"";
        NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"];
        NSArray<NSString *> *parts = [input componentsSeparatedByCharactersInSet:sep];
        WCHConfigManager *cfg = [WCHConfigManager shared];
        for (NSString *part in parts) {
            NSString *trimmed = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length == 0) continue;
            switch (weakSelf.mode) {
                case WCHRuleListModeKeywords: [cfg addKeywordRule:trimmed]; break;
                case WCHRuleListModeSources:  [cfg addSourceRule:trimmed]; break;
                case WCHRuleListModeWhitelist: [cfg addWhitelistedAuthor:trimmed]; break;
                case WCHRuleListModeTargetUsers: [cfg addTargetUser:trimmed]; break;
            }
        }
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self currentItems].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if ([self currentItems].count == 0) {
        return @"暂无规则，点击右上角「+」添加。左滑可删除已有规则。";
    }
    switch (self.mode) {
        case WCHRuleListModeKeywords:
            return @"将匹配朋友圈正文、转发文章标题、摘要及视频号文案。左滑删除。";
        case WCHRuleListModeSources:
            return @"将匹配转发来源公众号名、gh_xxx 原始ID、视频号作者、第三方App名及链接域名。左滑删除。";
        case WCHRuleListModeWhitelist:
            return @"匹配到的好友不会触发关键词或转发来源过滤（广告仍按开关拦截）。左滑删除。";
        case WCHRuleListModeTargetUsers:
            return @"在「仅对以下用户生效」模式下，匹配到的好友将应用朋友圈营销过滤规则。左滑删除。";
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"WCHRuleCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    NSArray<NSString *> *items = [self currentItems];
    NSString *rule = items[indexPath.row];
    cell.textLabel.text = rule;
    if ([rule hasPrefix:@"/"] && [rule hasSuffix:@"/"] && rule.length >= 2) {
        cell.detailTextLabel.text = @"正则匹配";
    } else if ([rule hasPrefix:@"="] && rule.length >= 2) {
        cell.detailTextLabel.text = @"精确匹配";
    } else {
        cell.detailTextLabel.text = @"包含匹配（不区分大小写）";
    }
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView
commitEditingStyle:(UITableViewCellEditingStyle)editingStyle
forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        WCHConfigManager *cfg = [WCHConfigManager shared];
        switch (self.mode) {
            case WCHRuleListModeKeywords: [cfg removeKeywordRuleAtIndex:indexPath.row]; break;
            case WCHRuleListModeSources:  [cfg removeSourceRuleAtIndex:indexPath.row]; break;
            case WCHRuleListModeWhitelist: [cfg removeWhitelistedAuthorAtIndex:indexPath.row]; break;
            case WCHRuleListModeTargetUsers: [cfg removeTargetUserAtIndex:indexPath.row]; break;
        }
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
}

@end

#pragma mark - Filter Scope (Contact Tags / Users) ViewController

@interface WCHScopeOption : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *detail;
@end

@implementation WCHScopeOption
@end

@interface WCHFilterScopeViewController : UITableViewController
@property (nonatomic, strong) NSArray<WCHScopeOption *> *tagOptions;
@end

@implementation WCHFilterScopeViewController

- (instancetype)init {
    if (@available(iOS 13.0, *)) {
        return [super initWithStyle:UITableViewStyleInsetGrouped];
    }
    return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"过滤生效范围";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self
                                                      action:@selector(onManualAddTapped)];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadWeChatTags];
    [self.tableView reloadData];
}

- (void)reloadWeChatTags {
    WCHConfigManager *cfg = [WCHConfigManager shared];

    // Load Contact Tags from WeChat ContactTagMgr + merge any manually configured tags
    NSMutableArray<WCHScopeOption *> *tags = [NSMutableArray array];
    NSMutableSet<NSString *> *seenTags = [NSMutableSet set];
    ContactTagMgr *tagMgr = WCHGetService(@"ContactTagMgr");
    if (tagMgr && [tagMgr respondsToSelector:@selector(getAllLabelName)]) {
        NSArray *allNames = [tagMgr getAllLabelName];
        if ([allNames isKindOfClass:[NSArray class]]) {
            for (id n in allNames) {
                if (![n isKindOfClass:[NSString class]] || [(NSString *)n length] == 0) continue;
                NSString *name = (NSString *)n;
                if ([seenTags containsObject:name]) continue;
                [seenTags addObject:name];

                WCHScopeOption *opt = [[WCHScopeOption alloc] init];
                opt.key = name;
                opt.title = name;
                if ([tagMgr respondsToSelector:@selector(getContactsForTagName:)]) {
                    NSArray *members = [tagMgr getContactsForTagName:name];
                    if ([members isKindOfClass:[NSArray class]]) {
                        opt.detail = [NSString stringWithFormat:@"%lu 人", (unsigned long)members.count];
                    }
                }
                [tags addObject:opt];
            }
        }
    }
    for (NSString *savedTag in [cfg targetContactTags]) {
        if (![seenTags containsObject:savedTag]) {
            [seenTags addObject:savedTag];
            WCHScopeOption *opt = [[WCHScopeOption alloc] init];
            opt.key = savedTag;
            opt.title = savedTag;
            opt.detail = @"手动添加";
            [tags addObject:opt];
        }
    }
    self.tagOptions = [tags copy];
}

- (void)onManualAddTapped {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"手动添加通讯录标签名"
                                                                   message:@"也可直接勾选下方自动读取的微信标签，多个标签可用逗号分隔。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"例如：微商, 同事";
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *input = alert.textFields.firstObject.text ?: @"";
        NSCharacterSet *sep = [NSCharacterSet characterSetWithCharactersInString:@",，;；\n"];
        WCHConfigManager *cfg = [WCHConfigManager shared];
        for (NSString *part in [input componentsSeparatedByCharactersInSet:sep]) {
            NSString *trimmed = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length == 0) continue;
            [cfg addTargetContactTag:trimmed];
        }
        cfg.momentsFilterScopeMode = WCHMomentsFilterScopeSelectedOnly;
        [weakSelf reloadWeChatTags];
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 2; // Mode picker
        case 1: return MAX((NSInteger)self.tagOptions.count, 1);
        case 2: return 1; // Individual target users
        default: return 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"生效模式";
        case 1: return @"通讯录标签（点击勾选）";
        case 2: return @"指定单个好友";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"选择「仅对以下用户生效」时，仅当发圈人属于下方勾选的通讯录标签或指定好友，才应用关键词/来源过滤规则。朋友圈广告屏蔽不受此范围限制，始终全局生效。";
    }
    if (section == 2) {
        return @"提示：白名单优先级最高，若某好友同时在已选标签和好友白名单中，将不会被过滤。";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    WCHConfigManager *cfg = [WCHConfigManager shared];
    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        if (indexPath.row == 0) {
            cell.textLabel.text = @"所有好友（除白名单）";
            cell.detailTextLabel.text = @"对朋友圈中所有非白名单好友应用营销过滤";
            cell.accessoryType = (cfg.momentsFilterScopeMode == WCHMomentsFilterScopeAll)
                ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        } else {
            cell.textLabel.text = @"仅对以下用户生效";
            cell.detailTextLabel.text = @"仅对下方勾选的通讯录标签或指定好友应用营销过滤";
            cell.accessoryType = (cfg.momentsFilterScopeMode == WCHMomentsFilterScopeSelectedOnly)
                ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        }
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        return cell;
    }

    if (indexPath.section == 1) {
        if (self.tagOptions.count == 0) {
            UITableViewCell *empty = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            empty.textLabel.text = @"未读取到微信通讯录标签（可点右上角「+」手动添加）";
            empty.textLabel.textColor = [UIColor secondaryLabelColor];
            empty.textLabel.font = [UIFont systemFontOfSize:13];
            empty.selectionStyle = UITableViewCellSelectionStyleNone;
            return empty;
        }
        WCHScopeOption *opt = self.tagOptions[indexPath.row];
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.textLabel.text = opt.title;
        cell.detailTextLabel.text = opt.detail ?: @"";
        BOOL selected = [[cfg targetContactTags] containsObject:opt.key];
        cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return cell;
    }

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.text = @"管理指定生效好友";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu 人", (unsigned long)[cfg targetUsers].count];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    WCHConfigManager *cfg = [WCHConfigManager shared];
    if (indexPath.section == 0) {
        cfg.momentsFilterScopeMode = (indexPath.row == 0)
            ? WCHMomentsFilterScopeAll : WCHMomentsFilterScopeSelectedOnly;
        [tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
    } else if (indexPath.section == 1 && self.tagOptions.count > 0) {
        WCHScopeOption *opt = self.tagOptions[indexPath.row];
        [cfg toggleTargetContactTag:opt.key];
        if ([[cfg targetContactTags] containsObject:opt.key]) {
            cfg.momentsFilterScopeMode = WCHMomentsFilterScopeSelectedOnly;
        }
        [tableView reloadData];
    } else if (indexPath.section == 2) {
        WCHRuleListViewController *vc = [[WCHRuleListViewController alloc] initWithMode:WCHRuleListModeTargetUsers];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

@end

#pragma mark - Filter Records ViewController

@interface WCHFilterRecordsViewController : UITableViewController
@end

@implementation WCHFilterRecordsViewController

- (instancetype)init {
    if (@available(iOS 13.0, *)) {
        return [super initWithStyle:UITableViewStyleInsetGrouped];
    }
    return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"最近拦截记录";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"清空"
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(onClearTapped)];
}

- (void)onClearTapped {
    [[WCHConfigManager shared] clearFilterRecords];
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[[WCHConfigManager shared] recentFilterRecords].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    WCHConfigManager *cfg = [WCHConfigManager shared];
    return [NSString stringWithFormat:@"本次启动已拦截：广告 %lu 条 · 营销 %lu 条",
            (unsigned long)[cfg blockedAdCount],
            (unsigned long)[cfg filteredMarketingCount]];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"点击任意记录可快捷将发圈人加入白名单，或将其来源加入过滤规则。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"WCHRecordCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.textLabel.numberOfLines = 1;
        cell.detailTextLabel.numberOfLines = 3;
    }
    WCHFilterRecord *rec = [[WCHConfigManager shared] recentFilterRecords][indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"%@ · %@", rec.authorName ?: @"未知", rec.reason ?: @""];
    NSString *srcPart = rec.sourceLabel.length > 0 ? [NSString stringWithFormat:@"[来源: %@] ", rec.sourceLabel] : @"";
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%@", srcPart, rec.preview ?: @""];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray<WCHFilterRecord *> *records = [[WCHConfigManager shared] recentFilterRecords];
    if (indexPath.row >= (NSInteger)records.count) return;
    WCHFilterRecord *rec = records[indexPath.row];

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:rec.authorName
                                                                   message:rec.preview
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    if (rec.authorWxid.length > 0 || rec.authorName.length > 0) {
        NSString *target = rec.authorWxid.length > 0 ? rec.authorWxid : rec.authorName;
        [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"将「%@」加入白名单", rec.authorName]
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            [[WCHConfigManager shared] addWhitelistedAuthor:target];
        }]];
    }
    if (rec.sourceLabel.length > 0) {
        [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"屏蔽来源「%@」", rec.sourceLabel]
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            [[WCHConfigManager shared] addSourceRule:rec.sourceLabel];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

@end

#pragma mark - Main Settings ViewController

@implementation WCHSettingsViewController

- (instancetype)init {
    if (@available(iOS 13.0, *)) {
        return [super initWithStyle:UITableViewStyleInsetGrouped];
    }
    return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"WCHelper 助手";
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 4; // Chat & login features
        case 1: return 3; // Moments toggles
        case 2: return 4; // Scope + Moments rules
        case 3: return 5; // Logs & backup tools
        default: return 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"聊天增强";
        case 1: return @"朋友圈净化";
        case 2: return @"朋友圈过滤规则";
        case 3: return @"记录与工具";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"开启「不显示当前输入状态」后，对方不会看到“对方正在输入…”，不影响你查看对方状态。";
    }
    if (section == 3) {
        return @"WCHelper v1.0 · Target WeChat 8.0.62 (TrollStore)";
    }
    return nil;
}

- (UITableViewCell *)switchCellWithTitle:(NSString *)title subtitle:(NSString *)subtitle isOn:(BOOL)isOn tag:(NSInteger)tag {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = title;
    cell.detailTextLabel.text = subtitle;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = isOn;
    sw.tag = tag;
    [sw addTarget:self action:@selector(onSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}

- (UITableViewCell *)detailCellWithTitle:(NSString *)title value:(NSString *)value {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.text = title;
    cell.detailTextLabel.text = value;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    WCHConfigManager *cfg = [WCHConfigManager shared];
    if (indexPath.section == 0) {
        switch (indexPath.row) {
            case 0: return [self switchCellWithTitle:@"消息防撤回" subtitle:@"拦截撤回并插入本地提示" isOn:cfg.antiRevokeEnabled tag:100];
            case 1: return [self switchCellWithTitle:@"也防撤回自己发的消息" subtitle:@"默认关闭，允许自己正常撤回" isOn:cfg.antiRevokeSelfEnabled tag:101];
            case 2: return [self switchCellWithTitle:@"不显示当前输入状态" subtitle:@"阻止发送“正在输入”状态通知" isOn:cfg.hideTypingStatusEnabled tag:102];
            case 3: return [self switchCellWithTitle:@"iPad 模式登录" subtitle:@"支持扫码双设备同时在线（切换后重启微信生效）" isOn:cfg.ipadModeEnabled tag:103];
        }
    } else if (indexPath.section == 1) {
        switch (indexPath.row) {
            case 0: return [self switchCellWithTitle:@"屏蔽朋友圈广告" subtitle:@"拉取与展示双层拦截推广内容" isOn:cfg.blockMomentsAdsEnabled tag:200];
            case 1: return [self switchCellWithTitle:@"朋友圈营销内容过滤" subtitle:@"按下方关键词和转发来源规则过滤" isOn:cfg.filterMomentsMarketingEnabled tag:201];
            case 2: return [self switchCellWithTitle:@"屏蔽微商标记动态" subtitle:@"过滤微信标记为微商折叠的动态" isOn:cfg.filterWeiShangEnabled tag:202];
        }
    } else if (indexPath.section == 2) {
        switch (indexPath.row) {
            case 0: {
                NSString *scopeText = @"所有好友";
                if (cfg.momentsFilterScopeMode == WCHMomentsFilterScopeSelectedOnly) {
                    NSUInteger t = [cfg targetContactTags].count;
                    NSUInteger u = [cfg targetUsers].count;
                    scopeText = [NSString stringWithFormat:@"仅指定(%lu标签/%lu人)",
                                 (unsigned long)t, (unsigned long)u];
                }
                return [self detailCellWithTitle:@"对以下用户生效" value:scopeText];
            }
            case 1: return [self detailCellWithTitle:@"自定义关键词" value:[NSString stringWithFormat:@"%lu 条", (unsigned long)[cfg keywordRules].count]];
            case 2: return [self detailCellWithTitle:@"转发来源过滤（公众号/视频号/App）" value:[NSString stringWithFormat:@"%lu 条", (unsigned long)[cfg sourceRules].count]];
            case 3: return [self detailCellWithTitle:@"好友白名单" value:[NSString stringWithFormat:@"%lu 人", (unsigned long)[cfg whitelistedAuthors].count]];
        }
    } else if (indexPath.section == 3) {
        switch (indexPath.row) {
            case 0: {
                NSString *summary = [NSString stringWithFormat:@"广告%lu / 营销%lu",
                                     (unsigned long)[cfg blockedAdCount],
                                     (unsigned long)[cfg filteredMarketingCount]];
                return [self detailCellWithTitle:@"最近拦截记录" value:summary];
            }
            case 1: return [self detailCellWithTitle:@"立即刷新朋友圈列表" value:@""];
            case 2: return [self detailCellWithTitle:@"导出配置 JSON 到剪贴板" value:@""];
            case 3: return [self detailCellWithTitle:@"从剪贴板导入配置 JSON" value:@""];
            case 4: return [self detailCellWithTitle:@"查看插件运行日志" value:@""];
        }
    }
    return [[UITableViewCell alloc] init];
}

- (void)onSwitchChanged:(UISwitch *)sender {
    WCHConfigManager *cfg = [WCHConfigManager shared];
    switch (sender.tag) {
        case 100: cfg.antiRevokeEnabled = sender.on; break;
        case 101: cfg.antiRevokeSelfEnabled = sender.on; break;
        case 102: cfg.hideTypingStatusEnabled = sender.on; break;
        case 103:
            cfg.ipadModeEnabled = sender.on;
            [self showToastTitle:@"需要重启微信"
                         message:sender.on
                            ? @"已开启 iPad 模式登录，请彻底关闭并重新打开微信以生效。"
                            : @"已关闭 iPad 模式登录，请彻底关闭并重新打开微信恢复 iPhone 模式。"];
            break;
        case 200: cfg.blockMomentsAdsEnabled = sender.on; break;
        case 201: cfg.filterMomentsMarketingEnabled = sender.on; break;
        case 202: cfg.filterWeiShangEnabled = sender.on; break;
    }
}

- (void)showToastTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            WCHFilterScopeViewController *vc = [[WCHFilterScopeViewController alloc] init];
            [self.navigationController pushViewController:vc animated:YES];
        } else {
            WCHRuleListMode mode = (WCHRuleListMode)(indexPath.row - 1);
            WCHRuleListViewController *vc = [[WCHRuleListViewController alloc] initWithMode:mode];
            [self.navigationController pushViewController:vc animated:YES];
        }
    } else if (indexPath.section == 3) {
        switch (indexPath.row) {
            case 0: {
                WCHFilterRecordsViewController *vc = [[WCHFilterRecordsViewController alloc] init];
                [self.navigationController pushViewController:vc animated:YES];
                break;
            }
            case 1: {
                [WCHMomentsFilterHook reloadMomentsTimeline];
                [self showToastTitle:@"已刷新" message:@"朋友圈数据源已按当前规则重新过滤。"];
                break;
            }
            case 2: {
                NSString *json = [[WCHConfigManager shared] exportConfigJSON];
                [UIPasteboard generalPasteboard].string = json;
                [self showToastTitle:@"导出成功" message:@"配置 JSON 已复制到剪贴板。"];
                break;
            }
            case 3: {
                NSString *clip = [UIPasteboard generalPasteboard].string ?: @"";
                NSError *err = nil;
                if ([[WCHConfigManager shared] importConfigJSON:clip error:&err]) {
                    [self.tableView reloadData];
                    [self showToastTitle:@"导入成功" message:@"配置已生效并自动刷新朋友圈。"];
                } else {
                    [self showToastTitle:@"导入失败" message:err.localizedDescription ?: @"剪贴板中不是有效的 JSON 配置"];
                }
                break;
            }
            case 4: {
                NSString *logs = WCHRecentLogContents(16384);
                UIViewController *logVC = [[UIViewController alloc] init];
                logVC.title = @"运行日志";
                UITextView *tv = [[UITextView alloc] initWithFrame:CGRectZero];
                tv.editable = NO;
                tv.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
                tv.text = logs.length > 0 ? logs : @"(暂无日志)";
                tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                logVC.view = tv;
                [self.navigationController pushViewController:logVC animated:YES];
                break;
            }
        }
    }
}

@end
