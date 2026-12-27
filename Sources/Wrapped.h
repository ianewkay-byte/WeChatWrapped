#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const WrappedName;
FOUNDATION_EXPORT NSString * const WrappedVersionString;
FOUNDATION_EXPORT NSString * const WrappedBundleIdentifier;
FOUNDATION_EXPORT NSString * const WrappedInternationalBundleIdentifier;

FOUNDATION_EXPORT NSString * WrappedCacheDirectory(void);
FOUNDATION_EXPORT NSString * WrappedSafeString(id _Nullable value);
FOUNDATION_EXPORT NSString * WrappedTrimString(NSString * _Nullable value);
FOUNDATION_EXPORT NSString * WrappedHumanCount(int64_t value);
FOUNDATION_EXPORT NSString * WrappedExactCount(int64_t value);
FOUNDATION_EXPORT NSString * WrappedMD5String(NSString *string);
FOUNDATION_EXPORT NSString * WrappedMD5Data(NSData *data);
FOUNDATION_EXPORT BOOL WrappedIsHex32(NSString *string);

/// Plain snapshot of everything the report screen needs. Every property is JSON-safe.
@interface WrappedReport : NSObject

- (instancetype)initWithYear:(NSInteger)year;

@property (nonatomic, assign) NSInteger year;
@property (nonatomic, assign) NSTimeInterval generatedAt;
@property (nonatomic, assign) NSTimeInterval scanSeconds;

@property (nonatomic, assign) int64_t totalMessages;
@property (nonatomic, assign) int64_t sentMessages;
@property (nonatomic, assign) int64_t receivedMessages;
@property (nonatomic, assign) int64_t systemMessages;
@property (nonatomic, assign) int64_t activeDays;
@property (nonatomic, assign) NSInteger longestStreak;

@property (nonatomic, strong) NSArray<NSNumber *> *monthly;
@property (nonatomic, strong) NSArray<NSNumber *> *hourly;
@property (nonatomic, strong) NSArray<NSNumber *> *weekday;

@property (nonatomic, assign) int64_t textMessages;
@property (nonatomic, assign) int64_t textCharacters;
@property (nonatomic, assign) int64_t longestTextLength;
@property (nonatomic, assign) int64_t emojiOccurrences;

@property (nonatomic, assign) int64_t typeText;
@property (nonatomic, assign) int64_t typeImage;
@property (nonatomic, assign) int64_t typeVoice;
@property (nonatomic, assign) int64_t typeVideo;
@property (nonatomic, assign) int64_t typeSticker;
@property (nonatomic, assign) int64_t typeApp;
@property (nonatomic, assign) int64_t typeLocation;
@property (nonatomic, assign) int64_t typeCall;
@property (nonatomic, assign) int64_t typeContact;
@property (nonatomic, assign) int64_t typeOther;

@property (nonatomic, strong) NSArray<NSDictionary<NSString *, id> *> *topWords;
@property (nonatomic, strong) NSArray<NSDictionary<NSString *, id> *> *topEmojis;
@property (nonatomic, strong) NSArray<NSDictionary<NSString *, id> *> *topContacts;
@property (nonatomic, strong) NSArray<NSDictionary<NSString *, id> *> *topGroups;

@property (nonatomic, assign) int64_t deepNightMessages;
@property (nonatomic, assign) NSInteger longestVoiceSeconds;
@property (nonatomic, assign) int64_t voiceSecondsTotal;
@property (nonatomic, assign) int64_t redPacketCount;
@property (nonatomic, assign) int64_t transferCount;
@property (nonatomic, assign) int64_t fileMessageCount;
@property (nonatomic, assign) int64_t linkCount;
@property (nonatomic, assign) int64_t miniProgramCount;

@property (nonatomic, strong, nullable) NSDictionary<NSString *, id> *firstMessage;
@property (nonatomic, strong, nullable) NSDictionary<NSString *, id> *lastMessage;
@property (nonatomic, copy) NSString *mostActiveDay;
@property (nonatomic, assign) int64_t mostActiveDayCount;

@property (nonatomic, strong) NSArray<NSString *> *personalityTags;
@property (nonatomic, strong) NSArray<NSString *> *warnings;

@property (nonatomic, assign) NSInteger accountsFound;
@property (nonatomic, assign) NSInteger dbFilesFound;
@property (nonatomic, assign) NSInteger dbFilesUsed;
@property (nonatomic, assign) NSInteger chatTablesScanned;
@property (nonatomic, assign) NSInteger chatTablesFailed;
@property (nonatomic, assign) int64_t compressedDecoded;
@property (nonatomic, assign) int64_t compressedFailed;
@property (nonatomic, assign) int64_t wordSamples;
@property (nonatomic, assign) BOOL wordsCompleted;
@property (nonatomic, assign) BOOL hasData;
@property (nonatomic, copy) NSString *probeSummary;

- (NSDictionary<NSString *, id> *)dictionaryRepresentation;
+ (nullable instancetype)reportFromDictionary:(NSDictionary<NSString *, id> *)dictionary;

@end

@interface WrappedCancelToken : NSObject
@property (atomic, assign) BOOL cancelled;
@end

@interface WrappedStats : NSObject

+ (WrappedReport *)generateReportForYear:(NSInteger)year
                                progress:(nullable void (^)(NSString *stage, double fraction))progress
                               cancelled:(nullable BOOL (^)(void))cancelled;

+ (nullable WrappedReport *)cachedReportForYear:(NSInteger)year;
+ (void)saveReport:(WrappedReport *)report;
+ (void)clearCaches;

+ (NSString *)probeText;
+ (NSString *)probePath;

@end

@interface WrappedUI : NSObject
+ (instancetype)shared;
- (void)start;
@end

NS_ASSUME_NONNULL_END
