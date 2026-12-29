#import "WCHIpadModeHook.h"
#import "../Common/WCHRuntimeUtils.h"
#import "../Core/WCHConfigManager.h"
#import <UIKit/UIKit.h>

static NSString * const kWCHIpadModelName = @"iPad";
static NSString * const kWCHIpadPlatformId = @"iPad14,5";
static NSInteger const kWCHLoginModeBtnTag = 0x57434801;

static BOOL gIpadModeActiveAtLaunch = NO;

static NSString *(*gOrigDeviceModel)(id, SEL) = NULL;
static NSString *(*gOrigDeviceLocalizedModel)(id, SEL) = NULL;
static NSString *(*gOrigDevicePlatform)(id, SEL) = NULL;
static NSString *(*gOrigGetSysInfoByName)(id, SEL, char *) = NULL;
static BOOL (*gOrigIsSupportSplitView)(id, SEL) = NULL;
static BOOL (*gOrigCanUseInAppSplitView)(id, SEL) = NULL;
static BOOL (*gOrigUseIpadCss)(id, SEL) = NULL;
static void (*gOrigAccountViewDidAppear)(id, SEL, BOOL) = NULL;

#pragma mark - Login Page Mode Switcher Target

@interface WCHLoginModeSwitchHandler : NSObject
+ (instancetype)shared;
- (void)onSwitchButtonTapped:(UIButton *)sender;
@end

@implementation WCHLoginModeSwitchHandler

+ (instancetype)shared {
    static WCHLoginModeSwitchHandler *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WCHLoginModeSwitchHandler alloc] init];
    });
    return inst;
}

- (UIViewController *)topViewControllerFromView:(UIView *)view {
    UIResponder *resp = view;
    while (resp) {
        if ([resp isKindOfClass:[UIViewController class]]) {
            return (UIViewController *)resp;
        }
        resp = resp.nextResponder;
    }
    return nil;
}

- (void)onSwitchButtonTapped:(UIButton *)sender {
    UIViewController *vc = [self topViewControllerFromView:sender];
    if (!vc) return;

    BOOL currentIpad = gIpadModeActiveAtLaunch;
    NSString *curDesc = currentIpad ? @"iPad 模式（双设备扫码登录）" : @"iPhone 模式（主设备登录）";
    NSString *nextDesc = currentIpad ? @"iPhone 模式" : @"iPad 模式";

    NSString *msg = [NSString stringWithFormat:@"当前：%@\n\n切换为「%@」需要重启微信生效，点击确认后将保存设置并自动退出微信，重新打开即可。", curDesc, nextDesc];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"切换登录模式"
                                                                   message:msg
                                                            preferredStyle:UIAlertControllerStyleAlert];

    [alert addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"切换为%@并退出", nextDesc]
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
        [WCHConfigManager shared].ipadModeEnabled = !currentIpad;
        [[WCHConfigManager shared] save];
        WCHLog(@"IpadMode: user switched ipadModeEnabled -> %d from login screen, exiting to apply", !currentIpad);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            exit(0);
        });
    }]];

    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];

    [vc presentViewController:alert animated:YES completion:nil];
}

@end

#pragma mark - Device / UI Hooks

static NSString *WCH_deviceModel(id self, SEL _cmd) {
    if (gIpadModeActiveAtLaunch) {
        return kWCHIpadModelName;
    }
    return gOrigDeviceModel ? gOrigDeviceModel(self, _cmd) : @"iPhone";
}

static NSString *WCH_deviceLocalizedModel(id self, SEL _cmd) {
    if (gIpadModeActiveAtLaunch) {
        return kWCHIpadModelName;
    }
    return gOrigDeviceLocalizedModel ? gOrigDeviceLocalizedModel(self, _cmd) : @"iPhone";
}

static NSString *WCH_devicePlatform(id self, SEL _cmd) {
    if (gIpadModeActiveAtLaunch) {
        return kWCHIpadPlatformId;
    }
    return gOrigDevicePlatform ? gOrigDevicePlatform(self, _cmd) : @"";
}

static NSString *WCH_getSysInfoByName(id self, SEL _cmd, char *typeSpecifier) {
    if (gIpadModeActiveAtLaunch && typeSpecifier != NULL && strcmp(typeSpecifier, "hw.machine") == 0) {
        return kWCHIpadPlatformId;
    }
    return gOrigGetSysInfoByName ? gOrigGetSysInfoByName(self, _cmd, typeSpecifier) : nil;
}

static BOOL WCH_isSupportSplitView(id self, SEL _cmd) {
    if (gIpadModeActiveAtLaunch) {
        return NO;
    }
    return gOrigIsSupportSplitView ? gOrigIsSupportSplitView(self, _cmd) : NO;
}

static BOOL WCH_canUseInAppSplitView(id self, SEL _cmd) {
    if (gIpadModeActiveAtLaunch) {
        return NO;
    }
    return gOrigCanUseInAppSplitView ? gOrigCanUseInAppSplitView(self, _cmd) : NO;
}

static BOOL WCH_useIpadCss(id self, SEL _cmd) {
    if (gIpadModeActiveAtLaunch) {
        return NO;
    }
    return gOrigUseIpadCss ? gOrigUseIpadCss(self, _cmd) : NO;
}

#pragma mark - Login Screen Floating Mode Button

static BOOL WCHShouldShowModeButtonOnVC(UIViewController *vc) {
    NSString *clsName = NSStringFromClass([vc class]);
    static NSSet<NSString *> *targets = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        targets = [NSSet setWithArray:@[
            @"WCAccountLoginFirstViewController",
            @"WCAccountBackDeviceFirstViewController",
            @"WCAccountMainLoginViewController",
            @"WCAccountLoginLastUserViewController",
            @"WCAccountLoginByQRCodeViewController",
            @"WCAccountOneClickLoginViewController",
        ]];
    });
    return [targets containsObject:clsName];
}

static BOOL WCHIsRootFirstLoginVC(UIViewController *vc) {
    NSString *clsName = NSStringFromClass([vc class]);
    return [clsName isEqualToString:@"WCAccountLoginFirstViewController"] ||
           [clsName isEqualToString:@"WCAccountBackDeviceFirstViewController"] ||
           [clsName isEqualToString:@"WCAccountOneClickLoginViewController"];
}

static void WCHAttachLoginModeSwitchButton(UIViewController *vc) {
    if (!vc || !vc.view || !WCHShouldShowModeButtonOnVC(vc)) return;

    UIButton *btn = [vc.view viewWithTag:kWCHLoginModeBtnTag];
    NSString *title = gIpadModeActiveAtLaunch ? @" iPad 模式 ⇄ " : @" iPhone 模式 ⇄ ";
    if (!btn) {
        btn = [UIButton buttonWithType:UIButtonTypeSystem];
        btn.tag = kWCHLoginModeBtnTag;
        btn.translatesAutoresizingMaskIntoConstraints = NO;
        btn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        btn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
        btn.layer.cornerRadius = 15.0;
        btn.layer.borderWidth = 0.5;
        btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
        btn.contentEdgeInsets = UIEdgeInsetsMake(6, 10, 6, 10);
        [btn addTarget:[WCHLoginModeSwitchHandler shared]
                action:@selector(onSwitchButtonTapped:)
      forControlEvents:UIControlEventTouchUpInside];

        [vc.view addSubview:btn];

        // On root first screens WeChat places the Language button on top-right, so anchor top-left;
        // on pushed sub-screens WeChat places Back on top-left, so anchor top-right.
        UILayoutGuide *safe = vc.view.safeAreaLayoutGuide;
        if (WCHIsRootFirstLoginVC(vc)) {
            [NSLayoutConstraint activateConstraints:@[
                [btn.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16.0],
                [btn.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8.0],
                [btn.heightAnchor constraintEqualToConstant:30.0],
            ]];
        } else {
            [NSLayoutConstraint activateConstraints:@[
                [btn.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16.0],
                [btn.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8.0],
                [btn.heightAnchor constraintEqualToConstant:30.0],
            ]];
        }
    }
    [btn setTitle:title forState:UIControlStateNormal];
    [vc.view bringSubviewToFront:btn];
}

static void WCH_accountViewDidAppear(id self, SEL _cmd, BOOL animated) {
    if (gOrigAccountViewDidAppear) {
        gOrigAccountViewDidAppear(self, _cmd, animated);
    }
    if ([self isKindOfClass:[UIViewController class]]) {
        WCHAttachLoginModeSwitchButton((UIViewController *)self);
    }
}

@implementation WCHIpadModeHook

+ (void)install {
    // Always install login screen mode switcher so users can toggle iPhone <-> iPad before logging in.
    Class accountBaseCls = NSClassFromString(@"WCAccountBaseViewController");
    WCHHookInstanceMethod(accountBaseCls,
                          @selector(viewDidAppear:),
                          (IMP)WCH_accountViewDidAppear,
                          (IMP *)&gOrigAccountViewDidAppear);

    // Snapshot config once at launch because WeChat caches +[DeviceInfo isiPad] via dispatch_once.
    gIpadModeActiveAtLaunch = [WCHConfigManager shared].ipadModeEnabled;
    WCHLog(@"IpadMode: activeAtLaunch=%d", gIpadModeActiveAtLaunch);
    if (!gIpadModeActiveAtLaunch) {
        return;
    }

    Class uiDeviceCls = [UIDevice class];
    WCHHookInstanceMethod(uiDeviceCls,
                          @selector(model),
                          (IMP)WCH_deviceModel,
                          (IMP *)&gOrigDeviceModel);
    WCHHookInstanceMethod(uiDeviceCls,
                          @selector(localizedModel),
                          (IMP)WCH_deviceLocalizedModel,
                          (IMP *)&gOrigDeviceLocalizedModel);
    WCHHookInstanceMethod(uiDeviceCls,
                          NSSelectorFromString(@"platform"),
                          (IMP)WCH_devicePlatform,
                          (IMP *)&gOrigDevicePlatform);
    WCHHookClassMethod(uiDeviceCls,
                       NSSelectorFromString(@"getSysInfoByName:"),
                       (IMP)WCH_getSysInfoByName,
                       (IMP *)&gOrigGetSysInfoByName);

    // Keep single-column iPhone layout on iPhone screen while retaining iPad login protocol.
    Class deviceInfoCls = NSClassFromString(@"DeviceInfo");
    WCHHookClassMethod(deviceInfoCls,
                       NSSelectorFromString(@"isSupportSplitView"),
                       (IMP)WCH_isSupportSplitView,
                       (IMP *)&gOrigIsSupportSplitView);
    WCHHookClassMethod(deviceInfoCls,
                       NSSelectorFromString(@"canUseInAppSplitView"),
                       (IMP)WCH_canUseInAppSplitView,
                       (IMP *)&gOrigCanUseInAppSplitView);

    Class themeMgrCls = NSClassFromString(@"MMThemeManager");
    WCHHookClassMethod(themeMgrCls,
                       NSSelectorFromString(@"useiPadCss"),
                       (IMP)WCH_useIpadCss,
                       (IMP *)&gOrigUseIpadCss);
}

@end
