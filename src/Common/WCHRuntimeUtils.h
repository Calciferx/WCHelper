#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT void WCHLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
FOUNDATION_EXPORT NSString *WCHLogFilePath(void);
FOUNDATION_EXPORT NSString *WCHRecentLogContents(NSUInteger maxBytes);

/// Safely replaces an instance method implementation on `cls` and stores the original IMP.
/// Returns YES on success, NO if class or method does not exist.
FOUNDATION_EXPORT BOOL WCHHookInstanceMethod(Class _Nullable cls,
                                             SEL selector,
                                             IMP replacement,
                                             IMP _Nullable * _Nullable outOriginal);

/// Safely replaces a class method implementation on `cls` and stores the original IMP.
FOUNDATION_EXPORT BOOL WCHHookClassMethod(Class _Nullable cls,
                                          SEL selector,
                                          IMP replacement,
                                          IMP _Nullable * _Nullable outOriginal);

/// Helper to retrieve a WeChat user service via MMContext.
FOUNDATION_EXPORT id _Nullable WCHGetService(NSString *serviceClassName);

/// Helper to retrieve current logged-in WeChat username.
FOUNDATION_EXPORT NSString * _Nullable WCHCurrentUserName(void);

NS_ASSUME_NONNULL_END
