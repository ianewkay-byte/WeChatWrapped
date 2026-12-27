#import "Wrapped.h"
#import "WrappedUtil.h"
#import <objc/runtime.h>

NSString * const WrappedName = @"微信年鉴";
NSString * const WrappedVersionString = @"1.0.0";
NSString * const WrappedBundleIdentifier = @"com.tencent.xin";
NSString * const WrappedInternationalBundleIdentifier = @"com.tencent.xinWeChat";

NSString *WrappedCacheDirectory(void)
{
    static NSString *directory;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
        directory = [caches stringByAppendingPathComponent:@"Wrapped"];
        [[NSFileManager defaultManager] createDirectoryAtPath:directory
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
    });
    return directory;
}

@implementation WrappedCancelToken
@end

@implementation WrappedReport

- (instancetype)init
{
    return [self initWithYear:[NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date]];
}

- (instancetype)initWithYear:(NSInteger)year
{
    self = [super init];
    if (!self) return nil;
    _year = year;
    _generatedAt = 0;
    _scanSeconds = 0;
    _monthly = [self zeroArray:12];
    _hourly = [self zeroArray:24];
    _weekday = [self zeroArray:7];
    _topWords = @[];
    _topEmojis = @[];
    _topContacts = @[];
    _topGroups = @[];
    _personalityTags = @[];
    _warnings = @[];
    _mostActiveDay = @"";
    _probeSummary = @"";
    return self;
}

- (NSArray<NSNumber *> *)zeroArray:(NSUInteger)count
{
    NSMutableArray<NSNumber *> *array = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) [array addObject:@0];
    return array.copy;
}

static NSArray<NSString *> *WrappedReportPropertyNames(void)
{
    static NSArray<NSString *> *names;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableArray *list = [NSMutableArray array];
        unsigned int count = 0;
        objc_property_t *properties = class_copyPropertyList(WrappedReport.class, &count);
        for (unsigned int i = 0; i < count; i++) {
            const char *name = property_getName(properties[i]);
            if (name) [list addObject:[NSString stringWithUTF8String:name]];
        }
        free(properties);
        names = list.copy;
    });
    return names;
}

- (NSDictionary<NSString *, id> *)dictionaryRepresentation
{
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionaryWithCapacity:WrappedReportPropertyNames().count];
    for (NSString *name in WrappedReportPropertyNames()) {
        id value = nil;
        @try {
            value = [self valueForKey:name];
        } @catch (__unused NSException *exception) {
            value = nil;
        }
        if (value != nil && value != (id)NSNull.null) dictionary[name] = value;
    }
    return dictionary.copy;
}

+ (nullable instancetype)reportFromDictionary:(NSDictionary<NSString *, id> *)dictionary
{
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    NSInteger year = [dictionary[@"year"] integerValue];
    WrappedReport *report = [[WrappedReport alloc] initWithYear:year];
    for (NSString *name in WrappedReportPropertyNames()) {
        id value = dictionary[name];
        if (value == nil || value == (id)NSNull.null) continue;
        @try {
            [report setValue:value forKey:name];
        } @catch (__unused NSException *exception) {
            /* A field from an older cache may not fit; defaults remain. */
        }
    }
    if (![report.monthly isKindOfClass:NSArray.class] || report.monthly.count != 12) report.monthly = [report zeroArray:12];
    if (![report.hourly isKindOfClass:NSArray.class] || report.hourly.count != 24) report.hourly = [report zeroArray:24];
    if (![report.weekday isKindOfClass:NSArray.class] || report.weekday.count != 7) report.weekday = [report zeroArray:7];
    return report;
}

@end
