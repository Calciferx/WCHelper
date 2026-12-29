#import "WCHRuntimeUtils.h"
#import "WCHWeChatHeaders.h"
#import <os/log.h>

static dispatch_queue_t WCHLogQueue(void) {
    static dispatch_queue_t queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("com.wchelper.log", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

NSString *WCHLogFilePath(void) {
    static NSString *path = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray<NSString *> *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
        NSString *dir = [(docs.firstObject ?: NSTemporaryDirectory()) stringByAppendingPathComponent:@"WCHelper"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        path = [dir stringByAppendingPathComponent:@"wchelper.log"];
    });
    return path;
}

void WCHLog(NSString *format, ...) {
    if (!format) return;
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);

    static os_log_t logger = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        logger = os_log_create("com.wchelper.tweak", "general");
    });
    os_log(logger, "[WCHelper] %{public}@", msg);

    NSDate *now = [NSDate date];
    dispatch_async(WCHLogQueue(), ^{
        static NSDateFormatter *fmt = nil;
        if (!fmt) {
            fmt = [[NSDateFormatter alloc] init];
            fmt.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
        }
        NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [fmt stringFromDate:now], msg];
        NSString *path = WCHLogFilePath();
        NSFileManager *fm = [NSFileManager defaultManager];
        NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
        unsigned long long fileSize = [attrs fileSize];
        if (fileSize > 512 * 1024) {
            // Rotate when log exceeds 512 KB.
            [fm removeItemAtPath:path error:nil];
        }
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
        if (![fm fileExistsAtPath:path]) {
            [data writeToFile:path atomically:YES];
        } else {
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
            if (fh) {
                [fh seekToEndOfFile];
                [fh writeData:data];
                [fh closeFile];
            }
        }
    });
}

NSString *WCHRecentLogContents(NSUInteger maxBytes) {
    NSString *path = WCHLogFilePath();
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data.length) return @"";
    if (data.length > maxBytes) {
        data = [data subdataWithRange:NSMakeRange(data.length - maxBytes, maxBytes)];
    }
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
}

BOOL WCHHookInstanceMethod(Class cls, SEL selector, IMP replacement, IMP *outOriginal) {
    if (!cls || !selector || !replacement) {
        WCHLog(@"Hook skipped: invalid params for selector %@", NSStringFromSelector(selector));
        return NO;
    }
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) {
        WCHLog(@"Hook failed: -[%@ %@] not found", NSStringFromClass(cls), NSStringFromSelector(selector));
        return NO;
    }
    IMP orig = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    if (!class_addMethod(cls, selector, replacement, types)) {
        orig = method_setImplementation(method, replacement);
    }
    if (outOriginal) {
        *outOriginal = orig;
    }
    WCHLog(@"Hook installed: -[%@ %@]", NSStringFromClass(cls), NSStringFromSelector(selector));
    return YES;
}

BOOL WCHHookClassMethod(Class cls, SEL selector, IMP replacement, IMP *outOriginal) {
    if (!cls || !selector || !replacement) {
        WCHLog(@"Hook skipped: invalid params for +%@", NSStringFromSelector(selector));
        return NO;
    }
    Class metaCls = object_getClass((id)cls);
    Method method = class_getClassMethod(cls, selector);
    if (!metaCls || !method) {
        WCHLog(@"Hook failed: +[%@ %@] not found", NSStringFromClass(cls), NSStringFromSelector(selector));
        return NO;
    }
    IMP orig = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    if (!class_addMethod(metaCls, selector, replacement, types)) {
        orig = method_setImplementation(method, replacement);
    }
    if (outOriginal) {
        *outOriginal = orig;
    }
    WCHLog(@"Hook installed: +[%@ %@]", NSStringFromClass(cls), NSStringFromSelector(selector));
    return YES;
}

id WCHGetService(NSString *serviceClassName) {
    Class ctxClass = NSClassFromString(@"MMContext");
    Class svcClass = NSClassFromString(serviceClassName);
    if (!ctxClass || !svcClass) return nil;

    id ctx = nil;
    if ([ctxClass respondsToSelector:@selector(currentContext)]) {
        ctx = [ctxClass currentContext];
    }
    if (!ctx && [ctxClass respondsToSelector:@selector(activeUserContext)]) {
        ctx = [ctxClass activeUserContext];
    }
    if (!ctx) return nil;

    if ([ctx respondsToSelector:@selector(getService:)]) {
        return [ctx getService:svcClass];
    }
    if ([ctx respondsToSelector:@selector(serviceCenter)]) {
        id center = [ctx serviceCenter];
        if ([center respondsToSelector:@selector(getService:)]) {
            return [center getService:svcClass];
        }
    }
    return nil;
}

NSString *WCHCurrentUserName(void) {
    Class ctxClass = NSClassFromString(@"MMContext");
    if (ctxClass && [ctxClass respondsToSelector:@selector(currentUserName)]) {
        NSString *name = [ctxClass currentUserName];
        if (name.length > 0) return name;
    }
    id contactMgr = WCHGetService(@"CContactMgr");
    if (contactMgr && [contactMgr respondsToSelector:@selector(getSelfContact)]) {
        CBaseContact *selfContact = [contactMgr getSelfContact];
        if ([selfContact respondsToSelector:@selector(m_nsUsrName)]) {
            return selfContact.m_nsUsrName;
        }
    }
    return nil;
}
