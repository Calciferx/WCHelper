#import "WCHSettingsHook.h"
#import "../Common/WCHRuntimeUtils.h"
#import "../Common/WCHWeChatHeaders.h"
#import "../UI/WCHSettingsViewController.h"

static void (*gOrigReloadTableData)(id, SEL) = NULL;

static void WCH_openHelperSettings(id self, SEL _cmd) {
    UIViewController *vc = (UIViewController *)self;
    WCHSettingsViewController *settingsVC = [[WCHSettingsViewController alloc] init];
    if (vc.navigationController) {
        [vc.navigationController pushViewController:settingsVC animated:YES];
    } else {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
        [vc presentViewController:nav animated:YES completion:nil];
    }
}

static void WCH_reloadTableData(id self, SEL _cmd) {
    if (gOrigReloadTableData) {
        gOrigReloadTableData(self, _cmd);
    }

    @try {
        Ivar ivar = class_getInstanceVariable([self class], "m_tableViewMgr");
        if (!ivar) {
            WCHLog(@"SettingsHook: m_tableViewMgr ivar not found");
            return;
        }
        WCTableViewManager *mgr = object_getIvar(self, ivar);
        if (!mgr) return;

        Class secClass = NSClassFromString(@"WCTableViewSectionManager");
        Class cellClass = NSClassFromString(@"WCTableViewCellManager");
        if (!secClass || !cellClass) return;

        WCTableViewSectionManager *section = [secClass defaultSection];
        id cell = nil;
        if ([cellClass respondsToSelector:@selector(normalCellForSel:target:title:rightValue:)]) {
            cell = [cellClass normalCellForSel:@selector(wch_openHelperSettings)
                                        target:self
                                         title:@"WCHelper 助手"
                                    rightValue:@"v1.0"];
        } else if ([cellClass respondsToSelector:@selector(normalCellForSel:target:title:)]) {
            cell = [cellClass normalCellForSel:@selector(wch_openHelperSettings)
                                        target:self
                                         title:@"WCHelper 助手"];
        }
        if (section && cell) {
            [section addCell:cell];
            if ([mgr respondsToSelector:@selector(insertSection:At:)]) {
                [mgr insertSection:section At:0];
            } else if ([mgr respondsToSelector:@selector(addSection:)]) {
                [mgr addSection:section];
            }
            if ([mgr respondsToSelector:@selector(reloadTableView)]) {
                [mgr reloadTableView];
            }
        }
    } @catch (NSException *exception) {
        WCHLog(@"SettingsHook exception: %@", exception);
    }
}

@implementation WCHSettingsHook

+ (void)install {
    Class cls = NSClassFromString(@"NewSettingViewController");
    if (!cls) {
        WCHLog(@"SettingsHook: NewSettingViewController not found");
        return;
    }
    class_addMethod(cls, @selector(wch_openHelperSettings), (IMP)WCH_openHelperSettings, "v@:");
    WCHHookInstanceMethod(cls,
                          @selector(reloadTableData),
                          (IMP)WCH_reloadTableData,
                          (IMP *)&gOrigReloadTableData);
}

@end
