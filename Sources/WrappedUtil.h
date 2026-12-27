#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * WrappedProtoString(NSData * _Nullable data, int field);
FOUNDATION_EXPORT NSString * WrappedSanitizedPreview(NSString * _Nullable text, NSUInteger maxLength);
FOUNDATION_EXPORT NSString * WrappedDateStringFromTimestamp(int64_t timestamp, BOOL includeTime);
FOUNDATION_EXPORT NSString * WrappedFileHeaderHex(NSString *path, NSUInteger length);

NS_ASSUME_NONNULL_END
