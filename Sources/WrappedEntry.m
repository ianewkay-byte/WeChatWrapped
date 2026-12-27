#import "Wrapped.h"

__attribute__((constructor))
static void WrappedEntry(void)
{
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        if (![bundleID isEqualToString:WrappedBundleIdentifier] &&
            ![bundleID isEqualToString:WrappedInternationalBundleIdentifier]) {
            return;
        }
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [[WrappedUI shared] start];
            });
        });
    }
}
