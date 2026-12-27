#import "WrappedUtil.h"
#import "Wrapped.h"
#import <CommonCrypto/CommonDigest.h>
#import <time.h>
#import <stdio.h>

NSString *WrappedTrimString(NSString * _Nullable value)
{
    if (![value isKindOfClass:NSString.class]) return @"";
    return [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

NSString *WrappedSafeString(id _Nullable value)
{
    if (value == nil || value == (id)NSNull.null) return @"";
    if ([value isKindOfClass:NSString.class]) return value;
    if ([value isKindOfClass:NSNumber.class]) return [value stringValue];
    if ([value isKindOfClass:NSData.class]) {
        NSData *data = (NSData *)value;
        NSString *string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        return string ?: @"";
    }
    return [value description] ?: @"";
}

static NSString *WrappedTrimNumberString(NSString *string)
{
    if ([string containsString:@"."]) {
        NSCharacterSet *set = [NSCharacterSet characterSetWithCharactersInString:@"0"];
        while ([string hasSuffix:@"0"]) string = [string substringToIndex:string.length - 1];
        if ([string hasSuffix:@"."]) string = [string substringToIndex:string.length - 1];
    }
    return string;
}

NSString *WrappedHumanCount(int64_t value)
{
    int64_t magnitude = value < 0 ? -value : value;
    if (magnitude >= 100000000LL) {
        return [NSString stringWithFormat:@"%@亿", WrappedTrimNumberString([NSString stringWithFormat:@"%.2f", value / 100000000.0])];
    }
    if (magnitude >= 10000LL) {
        return [NSString stringWithFormat:@"%@万", WrappedTrimNumberString([NSString stringWithFormat:@"%.1f", value / 10000.0])];
    }
    return WrappedExactCount(value);
}

NSString *WrappedExactCount(int64_t value)
{
    static NSNumberFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSNumberFormatter alloc] init];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
        formatter.usesGroupingSeparator = YES;
        formatter.groupingSeparator = @",";
        formatter.groupingSize = 3;
    });
    @synchronized (formatter) {
        return [formatter stringFromNumber:@(value)] ?: [@(value) stringValue];
    }
}

NSString *WrappedMD5String(NSString *string)
{
    if (!string) return @"";
    NSData *data = [string dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *out = [NSMutableString stringWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) {
        [out appendFormat:@"%02x", digest[i]];
    }
    return out;
}

NSString *WrappedMD5Data(NSData *data)
{
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *out = [NSMutableString stringWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) {
        [out appendFormat:@"%02x", digest[i]];
    }
    return out;
}

BOOL WrappedIsHex32(NSString *string)
{
    if (![string isKindOfClass:NSString.class] || string.length != 32) return NO;
    static NSCharacterSet *hex;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    });
    return [string rangeOfCharacterFromSet:hex.invertedSet].location == NSNotFound;
}

static BOOL WrappedReadVarint(const uint8_t *bytes, size_t length, size_t *position, uint64_t *value)
{
    uint64_t result = 0;
    int shift = 0;
    while (*position < length && shift < 64) {
        uint8_t byte = bytes[(*position)++];
        result |= (uint64_t)(byte & 0x7F) << shift;
        if ((byte & 0x80) == 0) {
            if (value) *value = result;
            return YES;
        }
        shift += 7;
    }
    return NO;
}

/// Reads one length-delimited string field from a protobuf message. The
/// contact blobs only need fields 1/2/3, so a tiny wire-format walker is enough.
NSString *WrappedProtoString(NSData * _Nullable data, int field)
{
    if (![data isKindOfClass:NSData.class] || data.length == 0 || field <= 0) return @"";
    const uint8_t *bytes = data.bytes;
    size_t length = data.length;
    size_t position = 0;
    while (position < length) {
        uint64_t tag = 0;
        if (!WrappedReadVarint(bytes, length, &position, &tag)) break;
        int foundField = (int)(tag >> 3);
        int wireType = (int)(tag & 7);
        if (wireType == 0) {
            uint64_t ignored = 0;
            if (!WrappedReadVarint(bytes, length, &position, &ignored)) break;
            if (foundField == field) return [NSString stringWithFormat:@"%llu", ignored];
        } else if (wireType == 1) {
            if (position + 8 > length) break;
            position += 8;
        } else if (wireType == 2) {
            uint64_t chunkLength = 0;
            if (!WrappedReadVarint(bytes, length, &position, &chunkLength)) break;
            if (chunkLength > length - position) break;
            if (foundField == field) {
                NSString *string = [[NSString alloc] initWithBytes:bytes + position
                                                            length:(NSUInteger)chunkLength
                                                          encoding:NSUTF8StringEncoding];
                if (string.length > 0) return string;
            }
            position += (size_t)chunkLength;
        } else if (wireType == 5) {
            if (position + 4 > length) break;
            position += 4;
        } else {
            break;
        }
    }
    return @"";
}

NSString *WrappedSanitizedPreview(NSString * _Nullable text, NSUInteger maxLength)
{
    if (![text isKindOfClass:NSString.class]) return @"";
    NSString *clean = [text stringByReplacingOccurrencesOfString:@"\r" withString:@" "];
    clean = [clean stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    clean = [clean stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length > maxLength) {
        NSRange range = [clean rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, maxLength)];
        clean = [[clean substringWithRange:range] stringByAppendingString:@"…"];
    }
    return clean;
}

NSString *WrappedDateStringFromTimestamp(int64_t timestamp, BOOL includeTime)
{
    time_t t = (time_t)timestamp;
    struct tm value;
    localtime_r(&t, &value);
    char buffer[32];
    if (includeTime) {
        strftime(buffer, sizeof(buffer), "%Y-%m-%d %H:%M", &value);
    } else {
        strftime(buffer, sizeof(buffer), "%Y-%m-%d", &value);
    }
    return [NSString stringWithUTF8String:buffer] ?: @"";
}

NSString *WrappedFileHeaderHex(NSString *path, NSUInteger length)
{
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!handle) return @"";
    NSData *data = nil;
    @try {
        data = [handle readDataOfLength:length];
    } @catch (__unused NSException *exception) {
        data = nil;
    }
    @try { [handle closeFile]; } @catch (__unused NSException *exception) {}
    if (data.length == 0) return @"";
    NSMutableString *out = [NSMutableString stringWithCapacity:data.length * 2];
    const uint8_t *bytes = data.bytes;
    for (NSUInteger i = 0; i < data.length; i++) {
        [out appendFormat:@"%02x", bytes[i]];
    }
    return out;
}
