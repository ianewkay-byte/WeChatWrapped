#import "Wrapped.h"
#import "WrappedUtil.h"
#import "WrappedZstd.h"
#import <sqlite3.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/runtime.h>
#import <time.h>
#import <ctype.h>
#include <math.h>

static const NSUInteger kWrappedWordSampleCap = 150000;
static const NSUInteger kWrappedWordUniqueCap = 40000;
static const NSUInteger kWrappedEmojiUniqueCap = 4000;

#pragma mark - Private models

@interface WrappedAccountInfo : NSObject
@property (nonatomic, copy) NSString *root;
@property (nonatomic, copy) NSArray<NSString *> *dbFiles;
@property (nonatomic, copy, nullable) NSString *contactDB;
@property (nonatomic, copy, nullable) NSString *sessionDB;
@end
@implementation WrappedAccountInfo
@end

typedef struct {
    int64_t total, sent, received, system;
    int64_t textMessages, textCharacters, longestTextLength, emojiOccurrences;
    int64_t typeText, typeImage, typeVoice, typeVideo, typeSticker, typeApp;
    int64_t typeLocation, typeCall, typeContact, typeOther;
    int64_t deepNightMessages, longestVoiceSeconds, voiceSecondsTotal;
    int64_t redPacketCount, transferCount, fileMessageCount, linkCount, miniProgramCount;
    int64_t compressedDecoded, compressedFailed, wordSamples;
    int64_t monthly[12];
    int64_t hourly[24];
    int64_t weekday[7];
    unsigned char daySeen[366];
    int32_t dayCounts[366];
    int64_t maxDayCount;
    char maxDayString[16];
    int64_t firstTs, lastTs;
} WrappedCounters;

@interface WrappedScanState : NSObject {
@public
    WrappedCounters *c;
}
@property (nonatomic, strong) WrappedReport *report;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary *> *chats;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *words;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *emojis;
@property (nonatomic, strong) NSMutableArray<NSString *> *warnings;
@property (nonatomic, strong) NSMutableSet<NSString *> *warningSet;
@property (nonatomic, strong, nullable) NSData *messageDictionary;
@property (nonatomic, strong) NSSet<NSString *> *stopwords;
@property (nonatomic) CFLocaleRef locale;
@property (nonatomic, copy) NSString *currentChatMD5;
@property (nonatomic) BOOL currentGroup;
@property (nonatomic, strong, nullable) NSMutableDictionary<NSString *, id> *firstMessage;
@property (nonatomic, strong, nullable) NSMutableDictionary<NSString *, id> *lastMessage;
@end

@implementation WrappedScanState
- (instancetype)init
{
    self = [super init];
    if (!self) return nil;
    c = (WrappedCounters *)calloc(1, sizeof(WrappedCounters));
    _chats = [NSMutableDictionary dictionary];
    _words = [NSMutableDictionary dictionary];
    _emojis = [NSMutableDictionary dictionary];
    _warnings = [NSMutableArray array];
    _warningSet = [NSMutableSet set];
    _stopwords = [NSSet setWithArray:[self buildStopwords]];
    _locale = CFLocaleCreate(kCFAllocatorDefault, CFSTR("zh_CN"));
    return self;
}
- (NSArray<NSString *> *)buildStopwords
{
    return @[@"我们", @"你们", @"他们", @"她们", @"它们", @"这个", @"那个", @"这些", @"那些",
             @"就是", @"什么", @"怎么", @"怎么样", @"可以", @"不是", @"没有", @"一个", @"一些",
             @"现在", @"知道", @"觉得", @"但是", @"因为", @"所以", @"这样", @"那样", @"如果",
             @"还是", @"已经", @"可能", @"自己", @"今天", @"明天", @"昨天", @"时候", @"然后",
             @"这是", @"那是", @"一下", @"一样", @"出来", @"起来", @"过来", @"回去", @"东西",
             @"事情", @"问题", @"感觉", @"应该", @"需要", @"真的", @"有点", @"比较", @"非常",
             @"其实", @"而且", @"或者", @"只是", @"还有", @"这里", @"那里", @"大家", @"请问",
             @"谢谢", @"麻烦", @"好的", @"好吗", @"怎么样", @"有没有", @"是不是", @"为什么",
             @"多少", @"几个", @"这个月", @"上个月", @"明天见", @"晚安", @"早上好", @"晚上好"];
}
- (void)dealloc
{
    if (_locale) CFRelease(_locale);
    if (c) free(c);
}
@end

#pragma mark - Small helpers

static void WrappedAddWarning(WrappedScanState *state, NSString *warning)
{
    if (warning.length == 0) return;
    @synchronized (state.warningSet) {
        if ([state.warningSet containsObject:warning]) return;
        [state.warningSet addObject:warning];
        [state.warnings addObject:warning];
    }
}

static void WrappedAddWarningArray(NSMutableArray<NSString *> *warnings, NSMutableSet<NSString *> *set, NSString *warning)
{
    if (warning.length == 0 || !warnings || !set) return;
    if ([set containsObject:warning]) return;
    [set addObject:warning];
    [warnings addObject:warning];
}

static NSString *WrappedLower(NSString *string)
{
    return [string lowercaseString];
}

static NSString *WrappedFindColumn(NSArray<NSString *> *columns, NSArray<NSString *> *candidates)
{
    NSMutableDictionary<NSString *, NSString *> *map = [NSMutableDictionary dictionary];
    for (NSString *column in columns) {
        map[WrappedLower(column)] = column;
    }
    for (NSString *candidate in candidates) {
        NSString *found = map[WrappedLower(candidate)];
        if (found) return found;
    }
    return nil;
}

static NSString *WrappedQuotedIdentifier(NSString *identifier)
{
    return [NSString stringWithFormat:@"\"%@\"", [identifier stringByReplacingOccurrencesOfString:@"\"" withString:@"\"\""]];
}

static BOOL WrappedIsChatTableName(NSString *name)
{
    if (![name isKindOfClass:NSString.class] || ![name hasPrefix:@"Chat_"]) return NO;
    return WrappedIsHex32([name substringFromIndex:5]);
}

static BOOL WrappedNameIsChatDatabase(NSString *name)
{
    if ([name isEqualToString:@"MM.sqlite"]) return YES;
    if (![name hasPrefix:@"message_"] || ![name hasSuffix:@".sqlite"]) return NO;
    NSString *middle = [name substringWithRange:NSMakeRange(8, name.length - 8 - 7)];
    if (middle.length == 0) return NO;
    NSCharacterSet *nonDigits = [NSCharacterSet decimalDigitCharacterSet].invertedSet;
    return [middle rangeOfCharacterFromSet:nonDigits].location == NSNotFound;
}

static NSInteger WrappedMessageDBIndex(NSString *name)
{
    if ([name isEqualToString:@"MM.sqlite"]) return NSIntegerMax / 2;
    if ([name hasPrefix:@"message_"] && [name hasSuffix:@".sqlite"]) {
        NSString *middle = [name substringWithRange:NSMakeRange(8, name.length - 8 - 7)];
        return middle.integerValue;
    }
    return NSIntegerMax;
}

static NSArray<NSString *> *WrappedDBFilesInDirectory(NSString *dbDir)
{
    NSArray<NSString *> *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dbDir error:nil];
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    for (NSString *name in names ?: @[]) {
        if (!WrappedNameIsChatDatabase(name)) continue;
        NSString *path = [dbDir stringByAppendingPathComponent:name];
        BOOL isDir = NO;
        if (![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir] || isDir) continue;
        [files addObject:path];
    }
    [files sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSInteger ia = WrappedMessageDBIndex(a.lastPathComponent);
        NSInteger ib = WrappedMessageDBIndex(b.lastPathComponent);
        if (ia < ib) return NSOrderedAscending;
        if (ia > ib) return NSOrderedDescending;
        return [a compare:b];
    }];
    return files.copy;
}

static void WrappedAddAccountInfo(NSMutableArray<WrappedAccountInfo *> *accounts,
                                  NSMutableSet<NSString *> *seen,
                                  NSString *root,
                                  NSArray<NSString *> *dbFiles)
{
    if (dbFiles.count == 0 || [seen containsObject:root]) return;
    [seen addObject:root];
    WrappedAccountInfo *info = [WrappedAccountInfo new];
    info.root = root;
    info.dbFiles = dbFiles;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *contact = [root stringByAppendingPathComponent:@"DB/WCDB_Contact.sqlite"];
    if ([fm fileExistsAtPath:contact]) info.contactDB = contact;
    NSString *session = [root stringByAppendingPathComponent:@"session/session.db"];
    if ([fm fileExistsAtPath:session]) info.sessionDB = session;
    [accounts addObject:info];
}

static void WrappedDiscoverAccounts(NSMutableArray<WrappedAccountInfo *> *accounts)
{
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *docs = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSArray<NSString *> *children = [fm contentsOfDirectoryAtPath:docs error:nil] ?: @[];
    for (NSString *child in children) {
        if (!WrappedIsHex32(child)) continue;
        NSString *root = [docs stringByAppendingPathComponent:child];
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:root isDirectory:&isDir] || !isDir) continue;
        NSArray<NSString *> *dbs = WrappedDBFilesInDirectory([root stringByAppendingPathComponent:@"DB"]);
        WrappedAddAccountInfo(accounts, seen, root, dbs);
    }
    /* Old flat layout: Documents/MM.sqlite. */
    NSArray<NSString *> *legacy = WrappedDBFilesInDirectory(docs);
    if (legacy.count > 0) {
        WrappedAccountInfo *legacyInfo = [WrappedAccountInfo new];
        legacyInfo.root = docs;
        legacyInfo.dbFiles = legacy;
        NSString *contact = [docs stringByAppendingPathComponent:@"WCDB_Contact.sqlite"];
        if ([fm fileExistsAtPath:contact]) legacyInfo.contactDB = contact;
        NSString *session = [docs stringByAppendingPathComponent:@"session/session.db"];
        if ([fm fileExistsAtPath:session]) legacyInfo.sessionDB = session;
        if (![seen containsObject:docs]) {
            [seen addObject:docs];
            [accounts addObject:legacyInfo];
        }
    }
    if (accounts.count > 0) return;

    /* Fallback: a shallow recursive scan catches unusual layouts. */
    NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *grouped = [NSMutableDictionary dictionary];
    NSDirectoryEnumerator<NSString *> *enumerator = [fm enumeratorAtPath:docs];
    for (NSString *relative in enumerator) {
        NSString *name = relative.lastPathComponent;
        if (!WrappedNameIsChatDatabase(name)) continue;
        NSString *path = [docs stringByAppendingPathComponent:relative];
        NSString *dbDir = path.stringByDeletingLastPathComponent;
        if (![dbDir.lastPathComponent isEqualToString:@"DB"]) continue;
        NSString *root = dbDir.stringByDeletingLastPathComponent;
        if (!WrappedIsHex32(root.lastPathComponent)) continue;
        NSMutableArray *list = grouped[root];
        if (!list) { list = [NSMutableArray array]; grouped[root] = list; }
        [list addObject:path];
    }
    for (NSString *root in grouped) {
        NSArray *dbs = [grouped[root] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            NSInteger ia = WrappedMessageDBIndex(a.lastPathComponent);
            NSInteger ib = WrappedMessageDBIndex(b.lastPathComponent);
            return ia < ib ? NSOrderedAscending : (ia > ib ? NSOrderedDescending : NSOrderedSame);
        }];
        WrappedAddAccountInfo(accounts, seen, root, dbs);
    }
}

#pragma mark - File + SQLite helpers

/// 0 = plaintext SQLite, 1 = encrypted/not SQLite, 2 = missing/unreadable.
static int WrappedDatabaseKind(NSString *path)
{
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!handle) return 2;
    NSData *header = nil;
    @try { header = [handle readDataOfLength:16]; } @catch (__unused NSException *exception) { header = nil; }
    @try { [handle closeFile]; } @catch (__unused NSException *exception) {}
    if (!header || header.length < 16) return 2;
    return memcmp(header.bytes, "SQLite format 3\0", 16) == 0 ? 0 : 1;
}

static sqlite3 *WrappedOpenDB(NSString *path, NSMutableArray<NSString *> *tempDirs)
{
    if (path.length == 0) return NULL;
    sqlite3 *db = NULL;
    int rc = sqlite3_open_v2(path.fileSystemRepresentation, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, NULL);
    BOOL ok = (rc == SQLITE_OK && db != NULL);
    if (ok) {
        sqlite3_busy_timeout(db, 1500);
        sqlite3_stmt *stmt = NULL;
        rc = sqlite3_prepare_v2(db, "SELECT count(*) FROM sqlite_master", -1, &stmt, NULL);
        if (rc == SQLITE_OK) rc = sqlite3_step(stmt);
        if (rc != SQLITE_ROW) ok = NO;
        if (stmt) sqlite3_finalize(stmt);
    }
    if (ok) return db;
    if (db) { sqlite3_close(db); db = NULL; }

    /* A live WAL database can reject a read-only open; work on a private copy. */
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *tempDir = [NSTemporaryDirectory() stringByAppendingPathComponent:
                         [NSString stringWithFormat:@"WrappedDB-%@", NSUUID.UUID.UUIDString]];
    if (![fm createDirectoryAtPath:tempDir withIntermediateDirectories:YES attributes:nil error:nil]) return NULL;
    NSString *target = [tempDir stringByAppendingPathComponent:path.lastPathComponent];
    NSError *copyError = nil;
    if (![fm copyItemAtPath:path toPath:target error:&copyError]) {
        [fm removeItemAtPath:tempDir error:nil];
        return NULL;
    }
    for (NSString *suffix in @[@"-wal", @"-shm"]) {
        NSString *sidecar = [path stringByAppendingString:suffix];
        if ([fm fileExistsAtPath:sidecar]) {
            [fm copyItemAtPath:sidecar toPath:[target stringByAppendingString:suffix] error:nil];
        }
    }
    rc = sqlite3_open_v2(target.fileSystemRepresentation, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, NULL);
    if (rc == SQLITE_OK && db) {
        sqlite3_busy_timeout(db, 3000);
        if (tempDirs) [tempDirs addObject:tempDir];
        return db;
    }
    if (db) sqlite3_close(db);
    [fm removeItemAtPath:tempDir error:nil];
    return NULL;
}

static NSArray<NSString *> *WrappedQueryStrings(sqlite3 *db, NSString *sql)
{
    NSMutableArray<NSString *> *values = [NSMutableArray array];
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) != SQLITE_OK) {
        if (stmt) sqlite3_finalize(stmt);
        return values;
    }
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        const unsigned char *text = sqlite3_column_text(stmt, 0);
        if (text) {
            NSString *value = [NSString stringWithUTF8String:(const char *)text];
            if (value) [values addObject:value];
        }
    }
    sqlite3_finalize(stmt);
    return values;
}

static NSArray<NSString *> *WrappedTableNames(sqlite3 *db)
{
    return WrappedQueryStrings(db, @"SELECT name FROM sqlite_master WHERE type='table' ORDER BY name");
}

static NSArray<NSString *> *WrappedTableColumns(sqlite3 *db, NSString *table)
{
    NSMutableArray<NSString *> *columns = [NSMutableArray array];
    NSString *sql = [NSString stringWithFormat:@"PRAGMA table_info(%@)", WrappedQuotedIdentifier(table)];
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) != SQLITE_OK) {
        if (stmt) sqlite3_finalize(stmt);
        return columns;
    }
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        const unsigned char *name = sqlite3_column_text(stmt, 1);
        if (name) {
            NSString *string = [NSString stringWithUTF8String:(const char *)name];
            if (string) [columns addObject:string];
        }
    }
    sqlite3_finalize(stmt);
    return columns;
}

static BOOL WrappedTableExists(sqlite3 *db, NSString *table)
{
    return [WrappedTableNames(db) containsObject:table];
}

static NSString *WrappedTextAt(sqlite3_stmt *stmt, int column)
{
    const unsigned char *text = sqlite3_column_text(stmt, column);
    if (!text) return @"";
    return [NSString stringWithUTF8String:(const char *)text] ?: @"";
}

#pragma mark - Contacts and session names

static void WrappedAddContact(NSMutableDictionary<NSString *, NSMutableDictionary *> *contacts,
                              NSString *username,
                              NSString *displayName,
                              BOOL known)
{
    username = WrappedTrimString(username);
    if (username.length == 0) return;
    NSString *md5 = WrappedMD5String(username);
    NSDictionary *existing = contacts[md5];
    if (existing && known == NO && [existing[@"known"] boolValue]) return;
    if (existing && known == NO) return;
    displayName = WrappedTrimString(displayName);
    if (displayName.length == 0) displayName = username;
    BOOL isGroup = [username hasSuffix:@"@chatroom"];
    BOOL isOfficial = [username hasPrefix:@"gh_"];
    contacts[md5] = [@{
        @"username": username,
        @"name": displayName,
        @"group": @(isGroup),
        @"official": @(isOfficial),
        @"known": @(known)
    } mutableCopy];
}

static void WrappedLoadContactsFromDatabase(NSString *path,
                                           NSMutableDictionary<NSString *, NSMutableDictionary *> *contacts,
                                           NSMutableArray<NSString *> *tempDirs)
{
    if (path.length == 0 || WrappedDatabaseKind(path) != 0) return;
    sqlite3 *db = WrappedOpenDB(path, tempDirs);
    if (!db) return;
    NSArray<NSString *> *tables = WrappedTableNames(db);
    NSArray<NSString *> *candidateTables = @[@"Friend", @"OpenIMContact", @"Contact"];
    for (NSString *table in candidateTables) {
        if (![tables containsObject:table]) continue;
        NSArray<NSString *> *columns = WrappedTableColumns(db, table);
        NSString *userColumn = WrappedFindColumn(columns, @[@"userName", @"username", @"UsrName"]);
        if (!userColumn) continue;
        NSString *remarkColumn = WrappedFindColumn(columns, @[@"dbContactRemark", @"dbContactRemarkData"]);
        NSArray<NSString *> *fallbackCandidates = @[@"RemarkName", @"Remark", @"remark", @"NickName", @"nickname", @"nickName", @"Name", @"name", @"Alias", @"alias"];
        NSMutableArray<NSString *> *selected = [NSMutableArray arrayWithObject:userColumn];
        if (remarkColumn && ![selected containsObject:remarkColumn]) [selected addObject:remarkColumn];
        NSMutableArray<NSString *> *fallbackColumns = [NSMutableArray array];
        for (NSString *candidate in fallbackCandidates) {
            NSString *column = WrappedFindColumn(columns, @[candidate]);
            if (column && ![selected containsObject:column] && ![fallbackColumns containsObject:column]) {
                [fallbackColumns addObject:column];
                [selected addObject:column];
            }
        }
        NSMutableArray<NSString *> *quoted = [NSMutableArray array];
        for (NSString *column in selected) [quoted addObject:WrappedQuotedIdentifier(column)];
        NSString *sql = [NSString stringWithFormat:@"SELECT %@ FROM %@", [quoted componentsJoinedByString:@", "], WrappedQuotedIdentifier(table)];
        sqlite3_stmt *stmt = NULL;
        if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) != SQLITE_OK) {
            if (stmt) sqlite3_finalize(stmt);
            continue;
        }
        while (sqlite3_step(stmt) == SQLITE_ROW) {
            NSString *username = WrappedTextAt(stmt, 0);
            int nextIndex = 1;
            NSString *remark = nil, *nickname = nil, *alias = nil, *fallbackName = nil;
            if (remarkColumn) {
                if (sqlite3_column_type(stmt, nextIndex) == SQLITE_BLOB) {
                    const void *blob = sqlite3_column_blob(stmt, nextIndex);
                    int count = sqlite3_column_bytes(stmt, nextIndex);
                    if (blob && count > 0) {
                        NSData *data = [NSData dataWithBytes:blob length:(NSUInteger)count];
                        nickname = WrappedProtoString(data, 1);
                        alias = WrappedProtoString(data, 2);
                        remark = WrappedProtoString(data, 3);
                    }
                } else {
                    remark = WrappedTextAt(stmt, nextIndex);
                }
                nextIndex++;
            }
            for (NSUInteger i = 0; i < fallbackColumns.count; i++) {
                NSString *column = fallbackColumns[i];
                NSString *value = WrappedTextAt(stmt, (int)(nextIndex + i));
                if (value.length == 0) continue;
                NSString *lower = WrappedLower(column);
                if ([lower containsString:@"remark"]) { if (remark.length == 0) remark = value; }
                else if ([lower containsString:@"nick"] || [lower containsString:@"name"]) { if (nickname.length == 0) nickname = value; }
                else if ([lower containsString:@"alias"]) { if (alias.length == 0) alias = value; }
                if (fallbackName.length == 0) fallbackName = value;
            }
            NSString *display = remark.length ? remark : (nickname.length ? nickname : (alias.length ? alias : fallbackName));
            WrappedAddContact(contacts, username, display, YES);
        }
        sqlite3_finalize(stmt);
    }
    sqlite3_close(db);
}

static void WrappedLoadSessionNames(NSString *path,
                                    NSMutableDictionary<NSString *, NSMutableDictionary *> *contacts,
                                    NSMutableArray<NSString *> *tempDirs)
{
    if (path.length == 0 || WrappedDatabaseKind(path) != 0) return;
    sqlite3 *db = WrappedOpenDB(path, tempDirs);
    if (!db) return;
    NSArray<NSString *> *tables = WrappedTableNames(db);
    NSArray<NSString *> *candidates = @[@"SessionAbstract", @"Session", @"SessionInfo"];
    for (NSString *table in candidates) {
        if (![tables containsObject:table]) continue;
        NSArray<NSString *> *columns = WrappedTableColumns(db, table);
        NSString *column = WrappedFindColumn(columns, @[@"UsrName", @"userName", @"username"]);
        if (!column) continue;
        NSString *sql = [NSString stringWithFormat:@"SELECT DISTINCT %@ FROM %@", WrappedQuotedIdentifier(column), WrappedQuotedIdentifier(table)];
        for (NSString *username in WrappedQueryStrings(db, sql)) {
            WrappedAddContact(contacts, username, nil, NO);
        }
    }
    sqlite3_close(db);
}

#pragma mark - Zstd message dictionary

static NSString *WrappedMessageDictPath(void)
{
    NSBundle *bundle = NSBundle.mainBundle;
    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
    if (bundle.resourcePath) [candidates addObject:[bundle.resourcePath stringByAppendingPathComponent:@"MsgDict.zstd"]];
    if (bundle.bundlePath) [candidates addObject:[bundle.bundlePath stringByAppendingPathComponent:@"MsgDict.zstd"]];
    if (bundle.executablePath) [candidates addObject:[bundle.executablePath.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"MsgDict.zstd"]];
    for (NSString *path in candidates) {
        if ([NSFileManager.defaultManager fileExistsAtPath:path]) return path;
    }
    return @"";
}

static NSData *WrappedLoadMessageDictionary(NSString **warningOut)
{
    NSString *path = WrappedMessageDictPath();
    if (path.length == 0) {
        if (warningOut) *warningOut = @"未找到 MsgDict.zstd，压缩消息可能会被跳过";
        return nil;
    }
    NSData *encrypted = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    if (encrypted.length == 0) {
        if (warningOut) *warningOut = @"MsgDict.zstd 为空或读取失败，压缩消息可能会被跳过";
        return nil;
    }
    uint8_t *dictionary = NULL;
    size_t dictionaryLength = 0;
    if (!WrappedDecryptMessageDict(encrypted.bytes, encrypted.length, &dictionary, &dictionaryLength) || !dictionary) {
        if (warningOut) *warningOut = @"MsgDict.zstd 解密失败（微信版本可能变化），压缩消息可能会被跳过";
        return nil;
    }
    return [NSData dataWithBytesNoCopy:dictionary length:dictionaryLength freeWhenDone:YES];
}

#pragma mark - Regex helpers

static NSRegularExpression *WrappedEmojiRegex(void)
{
    static NSRegularExpression *regex;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        regex = [NSRegularExpression regularExpressionWithPattern:@"\\[[^\\[\\]\\r\\n]{1,10}\\]" options:0 error:nil];
    });
    return regex;
}

static NSRegularExpression *WrappedVoiceRegex(void)
{
    static NSRegularExpression *regex;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        regex = [NSRegularExpression regularExpressionWithPattern:@"voicelength=\"([0-9]+)\"" options:0 error:nil];
    });
    return regex;
}

static NSRegularExpression *WrappedAppTypeRegex(void)
{
    static NSRegularExpression *regex;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        regex = [NSRegularExpression regularExpressionWithPattern:@"<type>\\s*(?:<!\\[CDATA\\[)?\\s*([0-9]+)\\s*(?:\\]\\]>)?\\s*</type>" options:0 error:nil];
    });
    return regex;
}

#pragma mark - Message decoding + text processing

static BOOL WrappedIsZstdFrame(const uint8_t *bytes, size_t length)
{
    return bytes && length >= 4 && bytes[0] == 0x28 && bytes[1] == 0xB5 && bytes[2] == 0x2F && bytes[3] == 0xFD;
}

static NSString *WrappedDecodeMessage(sqlite3_stmt *stmt, int messageColumn, int markerColumn, WrappedScanState *state)
{
    int marker = -1;
    if (markerColumn >= 0 && sqlite3_column_type(stmt, markerColumn) != SQLITE_NULL) {
        marker = sqlite3_column_int(stmt, markerColumn);
    }
    int columnType = sqlite3_column_type(stmt, messageColumn);
    if (columnType == SQLITE_NULL) return @"";

    const uint8_t *bytes = NULL;
    size_t length = 0;
    if (columnType == SQLITE_BLOB) {
        bytes = (const uint8_t *)sqlite3_column_blob(stmt, messageColumn);
        length = (size_t)sqlite3_column_bytes(stmt, messageColumn);
    } else {
        bytes = (const uint8_t *)sqlite3_column_text(stmt, messageColumn);
        length = (size_t)sqlite3_column_bytes(stmt, messageColumn);
    }
    if (!bytes || length == 0) return @"";

    BOOL looksCompressed = WrappedIsZstdFrame(bytes, length);
    BOOL compressed = (marker >= 2) || looksCompressed;
    if (!compressed) {
        return [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding] ?: @"";
    }

    BOOL tryDictionaryFirst = YES;
    if (marker == 4 || marker == 5) tryDictionaryFirst = NO;
    uint8_t *decoded = NULL;
    size_t decodedLength = 0;
    NSData *dictionary = state.messageDictionary;
    if (tryDictionaryFirst) {
        if (dictionary.length > 0) {
            decoded = WrappedZstdDecompress(bytes, length, dictionary.bytes, dictionary.length, 4U * 1024U * 1024U, &decodedLength);
        }
        if (!decoded && (marker < 0 || marker == 2 || marker == 3 || marker > 5)) {
            decoded = WrappedZstdDecompress(bytes, length, NULL, 0, 4U * 1024U * 1024U, &decodedLength);
        }
    } else {
        decoded = WrappedZstdDecompress(bytes, length, NULL, 0, 4U * 1024U * 1024U, &decodedLength);
        if (!decoded && dictionary.length > 0) {
            decoded = WrappedZstdDecompress(bytes, length, dictionary.bytes, dictionary.length, 4U * 1024U * 1024U, &decodedLength);
        }
        if (!decoded) {
            decoded = WrappedZstdDecompress(bytes, length, NULL, 0, 4U * 1024U * 1024U, &decodedLength);
        }
    }
    if (!decoded) {
        state->c->compressedFailed++;
        return nil;
    }
    state->c->compressedDecoded++;
    NSString *result = [[NSString alloc] initWithBytes:decoded length:decodedLength encoding:NSUTF8StringEncoding];
    free(decoded);
    return result ?: @"";
}

static BOOL WrappedIsWordToken(NSString *token)
{
    if (token.length < 2 || token.length > 12) return NO;
    BOOL hasLetter = NO;
    for (NSUInteger i = 0; i < token.length; i++) {
        unichar c = [token characterAtIndex:i];
        if ((c >= 0x4E00 && c <= 0x9FFF) || (c >= 0x3400 && c <= 0x4DBF)) { hasLetter = YES; continue; }
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) { hasLetter = YES; continue; }
        if (c >= '0' && c <= '9') continue;
        if (c == '-' || c == '_') continue;
        return NO;
    }
    return hasLetter;
}

static void WrappedBumpToken(NSMutableDictionary<NSString *, NSNumber *> *map, NSString *token, NSUInteger cap)
{
    if (token.length == 0) return;
    NSNumber *old = map[token];
    if (old) map[token] = @(old.unsignedIntegerValue + 1);
    else if (map.count < cap) map[token] = @1;
}

static void WrappedTokenizeText(NSString *text, WrappedScanState *state)
{
    if (text.length == 0 || state.words.count >= kWrappedWordUniqueCap) return;
    CFStringTokenizerRef tokenizer = CFStringTokenizerCreate(kCFAllocatorDefault,
                                                              (__bridge CFStringRef)text,
                                                              CFRangeMake(0, (CFIndex)text.length),
                                                              kCFStringTokenizerUnitWord,
                                                              state.locale);
    if (!tokenizer) return;
    NSUInteger guard = 0;
    while (CFStringTokenizerAdvanceToNextToken(tokenizer) != kCFStringTokenizerTokenNone && guard++ < 600) {
        CFRange range = CFStringTokenizerGetCurrentTokenRange(tokenizer);
        if (range.location == kCFNotFound || range.length < 2 || range.length > 12) continue;
        if (range.location < 0 || (NSUInteger)(range.location + range.length) > text.length) continue;
        NSString *token = [text substringWithRange:NSMakeRange((NSUInteger)range.location, (NSUInteger)range.length)];
        token = WrappedTrimString(token);
        if (!WrappedIsWordToken(token)) continue;
        if ([state.stopwords containsObject:token]) continue;
        WrappedBumpToken(state.words, [token lowercaseString], kWrappedWordUniqueCap);
    }
    CFRelease(tokenizer);
}

static void WrappedProcessEmoji(NSString *text, WrappedScanState *state)
{
    if (text.length == 0) return;
    NSRegularExpression *regex = WrappedEmojiRegex();
    if (regex) {
        [regex enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length) usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
            if (!result || result.range.location == NSNotFound) return;
            NSString *key = [text substringWithRange:result.range];
            if (key.length == 0 || key.length > 12) return;
            WrappedBumpToken(state.emojis, key, kWrappedEmojiUniqueCap);
            state->c->emojiOccurrences++;
        }];
    }
    NSUInteger length = text.length;
    for (NSUInteger i = 0; i + 1 < length; i++) {
        unichar high = [text characterAtIndex:i];
        if (high >= 0xD83C && high <= 0xD83E) {
            unichar low = [text characterAtIndex:i + 1];
            if (low >= 0xDC00 && low <= 0xDFFF) {
                NSString *key = [text substringWithRange:NSMakeRange(i, 2)];
                WrappedBumpToken(state.emojis, key, kWrappedEmojiUniqueCap);
                state->c->emojiOccurrences++;
                i++;
            }
        }
    }
}

static NSString *WrappedStripGroupPrefix(NSString *text)
{
    if (text.length < 4) return text;
    NSRange range = [text rangeOfString:@":\n"];
    if (range.location == NSNotFound || range.location == 0 || range.location > 80) return text;
    NSString *prefix = [text substringToIndex:range.location];
    NSCharacterSet *bad = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    if ([prefix rangeOfCharacterFromSet:bad].location != NSNotFound) return text;
    if ([prefix rangeOfString:@"<"].location != NSNotFound) return text;
    return [text substringFromIndex:range.location + 2];
}

static NSInteger WrappedVoiceMilliseconds(NSString *xml)
{
    if (xml.length == 0) return 0;
    NSRegularExpression *regex = WrappedVoiceRegex();
    NSTextCheckingResult *match = [regex firstMatchInString:xml options:0 range:NSMakeRange(0, xml.length)];
    if (!match || match.numberOfRanges < 2) return 0;
    return [[xml substringWithRange:[match rangeAtIndex:1]] integerValue];
}

static int WrappedAppMessageType(NSString *xml)
{
    if (xml.length == 0) return -1;
    NSRegularExpression *regex = WrappedAppTypeRegex();
    NSTextCheckingResult *match = [regex firstMatchInString:xml options:0 range:NSMakeRange(0, xml.length)];
    if (!match || match.numberOfRanges < 2) return -1;
    return [[xml substringWithRange:[match rangeAtIndex:1]] intValue];
}

static NSString *WrappedPlaceholderForType(int type)
{
    switch (type) {
        case 1: return @"[文本]";
        case 3: return @"[图片]";
        case 34: return @"[语音]";
        case 43: case 62: return @"[视频]";
        case 47: return @"[表情]";
        case 48: return @"[位置]";
        case 49: return @"[卡片消息]";
        case 42: return @"[名片]";
        case 50: case 64: return @"[通话]";
        case 37: case 65: return @"[验证消息]";
        default: return @"[消息]";
    }
}

static BOOL WrappedTypeIsSystem(int type)
{
    return type == 1000 || type == 10000 || type == 10002;
}

#pragma mark - Scan one chat table

static int WrappedDetectOutgoingDes(sqlite3 *db, NSString *table, NSArray<NSString *> *columns)
{
    if (!WrappedFindColumn(columns, @[@"Des"]) || !WrappedFindColumn(columns, @[@"Status"])) return 0;
    NSString *sql = [NSString stringWithFormat:@"SELECT Des, Status FROM %@ LIMIT 2000", WrappedQuotedIdentifier(table)];
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) != SQLITE_OK) {
        if (stmt) sqlite3_finalize(stmt);
        return 0;
    }
    int candidate = NSIntegerMin;
    BOOL consistent = YES;
    BOOL sawOutgoingStatus = NO;
    while (sqlite3_step(stmt) == SQLITE_ROW) {
        int status = sqlite3_column_int(stmt, 1);
        if (status != 2) continue;
        int des = sqlite3_column_type(stmt, 0) == SQLITE_NULL ? -1 : sqlite3_column_int(stmt, 0);
        if (!sawOutgoingStatus) { candidate = des; sawOutgoingStatus = YES; }
        else if (candidate != des) { consistent = NO; break; }
    }
    sqlite3_finalize(stmt);
    if (consistent && sawOutgoingStatus && candidate >= 0) return candidate;
    return 0;
}

static BOOL WrappedCreateTimestampIsMilliseconds(sqlite3 *db, NSString *table, NSArray<NSString *> *columns)
{
    NSString *order = WrappedFindColumn(columns, @[@"MesLocalID"]) ? @"MesLocalID" : @"rowid";
    NSString *sql = [NSString stringWithFormat:@"SELECT CreateTime FROM %@ ORDER BY %@ DESC LIMIT 1", WrappedQuotedIdentifier(table), WrappedQuotedIdentifier(order)];
    sqlite3_stmt *stmt = NULL;
    BOOL milliseconds = NO;
    if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) == SQLITE_OK && sqlite3_step(stmt) == SQLITE_ROW) {
        if (sqlite3_column_type(stmt, 0) != SQLITE_NULL) {
            int64_t latest = sqlite3_column_int64(stmt, 0);
            if (latest > 100000000000LL) milliseconds = YES;
        }
    }
    if (stmt) sqlite3_finalize(stmt);
    return milliseconds;
}

static NSDictionary<NSString *, id> * _Nullable WrappedResolveMessagePreview(NSDictionary<NSString *, id> * _Nullable message,
                                                                               NSDictionary<NSString *, NSDictionary *> *contacts)
{
    if (!message) return nil;
    NSMutableDictionary *copy = [message mutableCopy];
    NSString *md5 = copy[@"chatMD5"] ?: @"";
    NSDictionary *info = contacts[md5];
    BOOL group = [info[@"group"] boolValue];
    BOOL known = [info[@"known"] boolValue];
    NSString *name = nil;
    if (known) name = info[@"name"];
    if (name.length == 0) {
        NSString *prefix = md5.length >= 6 ? [md5 substringToIndex:6] : md5;
        name = group ? [NSString stringWithFormat:@"群聊 %@", prefix]
                     : [NSString stringWithFormat:@"会话 %@", prefix];
    }
    copy[@"chatName"] = name;
    copy[@"group"] = @(group);
    return copy.copy;
}

static void WrappedStoreEdgeMessage(WrappedScanState *state,
                                    BOOL first,
                                    int64_t timestamp,
                                    NSString *preview,
                                    BOOL outgoing,
                                    int type)
{
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[@"time"] = @(timestamp);
    info[@"preview"] = preview.length ? preview : WrappedPlaceholderForType(type);
    info[@"chatMD5"] = state.currentChatMD5 ?: @"";
    info[@"outgoing"] = @(outgoing);
    info[@"type"] = @(type);
    if (first) state.firstMessage = info;
    else state.lastMessage = info;
}

static BOOL WrappedScanChatTable(sqlite3 *db,
                                 NSString *table,
                                 NSString *md5,
                                 BOOL isGroup,
                                 WrappedScanState *state,
                                 int64_t startTimestamp,
                                 int64_t endTimestamp)
{
    NSArray<NSString *> *columns = WrappedTableColumns(db, table);
    NSString *createColumn = WrappedFindColumn(columns, @[@"CreateTime"]);
    NSString *typeColumn = WrappedFindColumn(columns, @[@"Type"]);
    NSString *messageColumn = WrappedFindColumn(columns, @[@"Message"]);
    NSString *desColumn = WrappedFindColumn(columns, @[@"Des"]);
    if (!createColumn || !typeColumn || !messageColumn) return NO;
    NSString *markerColumn = WrappedFindColumn(columns, @[@"WCDB_CT_Message"]);
    int outgoingDes = WrappedDetectOutgoingDes(db, table, columns);
    BOOL milliseconds = WrappedCreateTimestampIsMilliseconds(db, table, columns);
    int64_t queryStart = milliseconds ? startTimestamp * 1000LL : startTimestamp;
    int64_t queryEnd = milliseconds ? endTimestamp * 1000LL : endTimestamp;

    NSArray<NSString *> *selected = @[createColumn, desColumn ?: @"0", typeColumn, messageColumn];
    NSString *selectPart = [selected componentsJoinedByString:@", "];
    if (markerColumn) {
        selectPart = [selectPart stringByAppendingFormat:@", %@", WrappedQuotedIdentifier(markerColumn)];
    }
    NSString *sql = [NSString stringWithFormat:@"SELECT %@ FROM %@ WHERE %@ >= ? AND %@ < ?",
                     selectPart, WrappedQuotedIdentifier(table), WrappedQuotedIdentifier(createColumn), WrappedQuotedIdentifier(createColumn)];
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) != SQLITE_OK) {
        if (stmt) sqlite3_finalize(stmt);
        return NO;
    }
    sqlite3_bind_int64(stmt, 1, queryStart);
    sqlite3_bind_int64(stmt, 2, queryEnd);

    state.currentChatMD5 = md5;
    state.currentGroup = isGroup;
    int64_t chatTotal = 0, chatSent = 0, chatReceived = 0;
    WrappedCounters *c = state->c;
    int markerIndex = markerColumn ? 4 : -1;
    int rc = SQLITE_OK;
    while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
        int64_t rawTime = sqlite3_column_int64(stmt, 0);
        int64_t timestamp = milliseconds ? rawTime / 1000LL : rawTime;
        if (timestamp < startTimestamp || timestamp >= endTimestamp) continue;
        int des = (desColumn && sqlite3_column_type(stmt, 1) != SQLITE_NULL) ? sqlite3_column_int(stmt, 1) : outgoingDes;
        int type = sqlite3_column_int(stmt, 2);
        BOOL outgoing = (des == outgoingDes);

        if (WrappedTypeIsSystem(type)) {
            c->system++;
            continue;
        }

        c->total++;
        if (outgoing) c->sent++; else c->received++;
        chatTotal++;
        if (outgoing) chatSent++; else chatReceived++;

        time_t wall = (time_t)timestamp;
        struct tm parts;
        localtime_r(&wall, &parts);
        int hour = parts.tm_hour;
        int month = parts.tm_mon;
        int weekday = parts.tm_wday;
        int yday = parts.tm_yday;
        if (month >= 0 && month < 12) c->monthly[month]++;
        if (hour >= 0 && hour < 24) c->hourly[hour]++;
        if (weekday >= 0 && weekday < 7) c->weekday[weekday]++;
        if (hour < 6) c->deepNightMessages++;
        if (yday >= 0 && yday < 366) {
            c->daySeen[yday] = 1;
            c->dayCounts[yday]++;
            if (c->dayCounts[yday] > c->maxDayCount) {
                c->maxDayCount = c->dayCounts[yday];
                snprintf(c->maxDayString, sizeof(c->maxDayString), "%04d-%02d-%02d",
                         parts.tm_year + 1900, parts.tm_mon + 1, parts.tm_mday);
            }
        }

        switch (type) {
            case 1: c->typeText++; break;
            case 3: c->typeImage++; break;
            case 34: c->typeVoice++; break;
            case 43: case 62: c->typeVideo++; break;
            case 47: c->typeSticker++; break;
            case 49: c->typeApp++; break;
            case 48: c->typeLocation++; break;
            case 42: c->typeContact++; break;
            case 50: case 64: c->typeCall++; break;
            default: c->typeOther++; break;
        }

        NSString *text = nil;
        if (type == 1 || type == 34 || type == 49) {
            text = WrappedDecodeMessage(stmt, 3, markerIndex, state);
            if (text.length > 0 && isGroup && !outgoing) text = WrappedStripGroupPrefix(text);
        }

        NSString *preview = nil;
        if (type == 1) {
            preview = WrappedSanitizedPreview(text, 52);
            if (preview.length == 0) preview = WrappedPlaceholderForType(type);
        } else {
            preview = WrappedPlaceholderForType(type);
        }

        if (c->firstTs == 0 || timestamp < c->firstTs) {
            c->firstTs = timestamp;
            WrappedStoreEdgeMessage(state, YES, timestamp, preview, outgoing, type);
        }
        if (timestamp >= c->lastTs) {
            c->lastTs = timestamp;
            WrappedStoreEdgeMessage(state, NO, timestamp, preview, outgoing, type);
        }

        if (type == 1 && text.length > 0) {
            c->textMessages++;
            int64_t length = (int64_t)text.length;
            c->textCharacters += length;
            if (length > c->longestTextLength) c->longestTextLength = length;
            WrappedProcessEmoji(text, state);
            if (c->wordSamples < (int64_t)kWrappedWordSampleCap) {
                WrappedTokenizeText(text, state);
                c->wordSamples++;
            }
        } else if (type == 34 && text.length > 0) {
            NSInteger millisecondsLength = WrappedVoiceMilliseconds(text);
            if (millisecondsLength > 0) {
                NSInteger seconds = (NSInteger)((millisecondsLength + 500) / 1000);
                if (seconds > c->longestVoiceSeconds) c->longestVoiceSeconds = seconds;
                c->voiceSecondsTotal += seconds;
            }
        } else if (type == 49 && text.length > 0) {
            int subtype = WrappedAppMessageType(text);
            switch (subtype) {
                case 2000: c->transferCount++; break;
                case 2001: c->redPacketCount++; break;
                case 5: c->linkCount++; break;
                case 6: c->fileMessageCount++; break;
                case 33: case 36: c->miniProgramCount++; break;
                case 51: c->linkCount++; break;
                default: break;
            }
        }
    }
    sqlite3_finalize(stmt);
    state.currentChatMD5 = @"";
    state.currentGroup = NO;

    if (chatTotal > 0) {
        NSMutableDictionary *entry = state.chats[md5];
        if (!entry) {
            entry = [NSMutableDictionary dictionaryWithObjectsAndKeys:@0, @"total", @0, @"sent", @0, @"received", nil];
            state.chats[md5] = entry;
        }
        entry[@"total"] = @([entry[@"total"] longLongValue] + chatTotal);
        entry[@"sent"] = @([entry[@"sent"] longLongValue] + chatSent);
        entry[@"received"] = @([entry[@"received"] longLongValue] + chatReceived);
    }
    return rc == SQLITE_DONE;
}

#pragma mark - Finalize

static NSArray<NSDictionary<NSString *, id> *> *WrappedSortedCounts(NSDictionary<NSString *, NSNumber *> *counts,
                                                                    NSUInteger limit,
                                                                    unsigned long long minimum)
{
    NSArray<NSString *> *keys = [counts.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        unsigned long long va = [counts[a] unsignedLongLongValue];
        unsigned long long vb = [counts[b] unsignedLongLongValue];
        if (va > vb) return NSOrderedAscending;
        if (va < vb) return NSOrderedDescending;
        return [a compare:b];
    }];
    NSMutableArray<NSDictionary<NSString *, id> *> *result = [NSMutableArray array];
    for (NSString *key in keys) {
        unsigned long long value = [counts[key] unsignedLongLongValue];
        if (value < minimum) break;
        [result addObject:@{@"text": key, @"count": @(value)}];
        if (result.count >= limit) break;
    }
    return result.copy;
}

static NSArray<NSString *> *WrappedBuildTags(WrappedReport *report)
{
    NSMutableArray<NSString *> *tags = [NSMutableArray array];
    double total = (double)MAX((int64_t)1, report.totalMessages);
    double sentRatio = (double)report.sentMessages / total;
    double deepRatio = (double)report.deepNightMessages / total;
    if (report.totalMessages == 0) {
        return @[@"静默观察者"];
    }
    if (deepRatio >= 0.18) [tags addObject:@"深夜话痨"];
    if (report.textMessages > 0 && (report.emojiOccurrences + report.typeSticker) >= report.textMessages) [tags addObject:@"表情包大户"];
    if (report.activeDays >= 300) [tags addObject:@"全勤选手"];
    if (sentRatio >= 0.65) [tags addObject:@"主动出击"];
    else if (sentRatio <= 0.30) [tags addObject:@"倾听者"];
    if (report.textMessages > 0 && (double)report.textCharacters / (double)report.textMessages >= 35.0) [tags addObject:@"长篇输出机"];
    if (report.typeVoice > 0 && report.typeVoice * 3 >= MAX((int64_t)1, report.textMessages)) [tags addObject:@"语音爱好者"];
    if (report.typeImage > 0 && report.typeImage >= MAX((int64_t)1, report.textMessages) / 2) [tags addObject:@"随手拍"];
    if (report.topContacts.count > 0 && report.totalMessages > 0) {
        NSDictionary *top = report.topContacts.firstObject;
        double topShare = [top[@"count"] doubleValue] / total;
        if (topShare >= 0.35) [tags addObject:@"专注一人"];
    }
    if (tags.count == 0) [tags addObject:@"微信常驻居民"];
    if (tags.count > 3) return [tags subarrayWithRange:NSMakeRange(0, 3)];
    return tags.copy;
}

static void WrappedFinalizeReport(WrappedScanState *state, NSDictionary<NSString *, NSDictionary *> *contacts)
{
    WrappedReport *report = state.report;
    WrappedCounters *c = state->c;
    report.totalMessages = c->total;
    report.sentMessages = c->sent;
    report.receivedMessages = c->received;
    report.systemMessages = c->system;
    report.textMessages = c->textMessages;
    report.textCharacters = c->textCharacters;
    report.longestTextLength = c->longestTextLength;
    report.emojiOccurrences = c->emojiOccurrences;
    report.typeText = c->typeText;
    report.typeImage = c->typeImage;
    report.typeVoice = c->typeVoice;
    report.typeVideo = c->typeVideo;
    report.typeSticker = c->typeSticker;
    report.typeApp = c->typeApp;
    report.typeLocation = c->typeLocation;
    report.typeCall = c->typeCall;
    report.typeContact = c->typeContact;
    report.typeOther = c->typeOther;
    report.deepNightMessages = c->deepNightMessages;
    report.longestVoiceSeconds = c->longestVoiceSeconds;
    report.voiceSecondsTotal = c->voiceSecondsTotal;
    report.redPacketCount = c->redPacketCount;
    report.transferCount = c->transferCount;
    report.fileMessageCount = c->fileMessageCount;
    report.linkCount = c->linkCount;
    report.miniProgramCount = c->miniProgramCount;
    report.compressedDecoded = c->compressedDecoded;
    report.compressedFailed = c->compressedFailed;
    report.wordSamples = c->wordSamples;

    NSMutableArray<NSNumber *> *monthly = [NSMutableArray arrayWithCapacity:12];
    for (int i = 0; i < 12; i++) [monthly addObject:@(c->monthly[i])];
    report.monthly = monthly.copy;
    NSMutableArray<NSNumber *> *hourly = [NSMutableArray arrayWithCapacity:24];
    for (int i = 0; i < 24; i++) [hourly addObject:@(c->hourly[i])];
    report.hourly = hourly.copy;
    NSMutableArray<NSNumber *> *weekday = [NSMutableArray arrayWithCapacity:7];
    for (int i = 0; i < 7; i++) [weekday addObject:@(c->weekday[i])];
    report.weekday = weekday.copy;

    int64_t activeDays = 0;
    int64_t longest = 0, current = 0;
    for (int i = 0; i < 366; i++) {
        if (c->daySeen[i]) {
            activeDays++;
            current++;
            if (current > longest) longest = current;
        } else {
            current = 0;
        }
    }
    report.activeDays = activeDays;
    report.longestStreak = (NSInteger)longest;
    report.mostActiveDay = c->maxDayString[0] ? ([NSString stringWithUTF8String:c->maxDayString] ?: @"") : @"";
    report.mostActiveDayCount = c->maxDayCount;
    report.hasData = c->total > 0;

    report.firstMessage = WrappedResolveMessagePreview(state.firstMessage, contacts);
    report.lastMessage = WrappedResolveMessagePreview(state.lastMessage, contacts);

    NSMutableArray<NSDictionary<NSString *, id> *> *contactsRows = [NSMutableArray array];
    NSMutableArray<NSDictionary<NSString *, id> *> *groupRows = [NSMutableArray array];
    for (NSString *md5 in state.chats) {
        NSDictionary *entry = state.chats[md5];
        int64_t total = [entry[@"total"] longLongValue];
        if (total <= 0) continue;
        NSDictionary *info = contacts[md5];
        if ([info[@"official"] boolValue]) continue;
        BOOL group = [info[@"group"] boolValue];
        NSString *name = nil;
        if ([info[@"known"] boolValue]) name = info[@"name"];
        if (name.length == 0) {
            NSString *prefix = md5.length >= 6 ? [md5 substringToIndex:6] : md5;
            name = group ? [NSString stringWithFormat:@"群聊 %@", prefix]
                         : [NSString stringWithFormat:@"会话 %@", prefix];
        }
        NSDictionary *row = @{
            @"md5": md5,
            @"name": name,
            @"count": @(total),
            @"sent": entry[@"sent"],
            @"received": entry[@"received"]
        };
        if (group) [groupRows addObject:row]; else [contactsRows addObject:row];
    }
    NSComparator rowComparator = ^NSComparisonResult(id a, id b) {
        NSDictionary *left = (NSDictionary *)a;
        NSDictionary *right = (NSDictionary *)b;
        int64_t va = [left[@"count"] longLongValue];
        int64_t vb = [right[@"count"] longLongValue];
        if (va > vb) return NSOrderedAscending;
        if (va < vb) return NSOrderedDescending;
        return [(NSString *)left[@"name"] compare:(NSString *)right[@"name"]];
    };
    [contactsRows sortUsingComparator:rowComparator];
    [groupRows sortUsingComparator:rowComparator];
    if (contactsRows.count > 5) [contactsRows removeObjectsInRange:NSMakeRange(5, contactsRows.count - 5)];
    if (groupRows.count > 5) [groupRows removeObjectsInRange:NSMakeRange(5, groupRows.count - 5)];
    report.topContacts = contactsRows.copy;
    report.topGroups = groupRows.copy;

    report.topWords = WrappedSortedCounts(state.words, 14, 2);
    report.topEmojis = WrappedSortedCounts(state.emojis, 10, 1);
    report.wordsCompleted = c->wordSamples < (int64_t)kWrappedWordSampleCap;
    report.personalityTags = WrappedBuildTags(report);
    report.warnings = state.warnings.copy;
    report.probeSummary = [NSString stringWithFormat:@"账号目录 %ld · 数据库 %ld/%ld · 会话表 %ld · 压缩消息 %lld/%lld",
                           (long)report.accountsFound,
                           (long)report.dbFilesUsed,
                           (long)report.dbFilesFound,
                           (long)report.chatTablesScanned,
                           report.compressedDecoded,
                           report.compressedDecoded + report.compressedFailed];
}

#pragma mark - Public stats entry

@implementation WrappedStats

+ (NSString *)reportPathForYear:(NSInteger)year
{
    return [WrappedCacheDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"report-%ld.json", (long)year]];
}

+ (nullable WrappedReport *)cachedReportForYear:(NSInteger)year
{
    NSData *data = [NSData dataWithContentsOfFile:[self reportPathForYear:year]];
    if (data.length == 0) return nil;
    id object = nil;
    @try {
        object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    } @catch (__unused NSException *exception) {
        object = nil;
    }
    if (![object isKindOfClass:NSDictionary.class]) return nil;
    WrappedReport *report = [WrappedReport reportFromDictionary:object];
    return report.year == year ? report : nil;
}

+ (void)saveReport:(WrappedReport *)report
{
    if (!report) return;
    NSDictionary *dictionary = report.dictionaryRepresentation;
    if (![NSJSONSerialization isValidJSONObject:dictionary]) return;
    NSData *data = [NSJSONSerialization dataWithJSONObject:dictionary options:0 error:nil];
    if (data.length == 0) return;
    [data writeToFile:[self reportPathForYear:report.year] atomically:YES];
}

+ (void)clearCaches
{
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray *files = [fm contentsOfDirectoryAtPath:WrappedCacheDirectory() error:nil];
    for (NSString *name in files ?: @[]) {
        [fm removeItemAtPath:[WrappedCacheDirectory() stringByAppendingPathComponent:name] error:nil];
    }
}

+ (WrappedReport *)generateReportForYear:(NSInteger)year
                                progress:(nullable void (^)(NSString *, double))progress
                               cancelled:(nullable BOOL (^)(void))cancelled
{
    NSDate *started = [NSDate date];
    WrappedReport *report = [[WrappedReport alloc] initWithYear:year];
    WrappedScanState *state = [WrappedScanState new];
    state.report = report;
    NSMutableArray<NSString *> *tempDirs = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableDictionary *> *contacts = [NSMutableDictionary dictionary];

    /* Local year window. */
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = NSTimeZone.localTimeZone;
    NSDateComponents *startComponents = [NSDateComponents new];
    startComponents.year = year;
    startComponents.month = 1;
    startComponents.day = 1;
    NSDate *startDate = [calendar dateFromComponents:startComponents];
    NSDateComponents *endComponents = [NSDateComponents new];
    endComponents.year = year + 1;
    endComponents.month = 1;
    endComponents.day = 1;
    NSDate *endDate = [calendar dateFromComponents:endComponents];
    int64_t startTimestamp = (int64_t)floor(startDate.timeIntervalSince1970);
    int64_t endTimestamp = (int64_t)floor(endDate.timeIntervalSince1970);

    if (progress) progress(@"正在定位微信数据…", 0.02);

    NSMutableArray<WrappedAccountInfo *> *accounts = [NSMutableArray array];
    WrappedDiscoverAccounts(accounts);
    report.accountsFound = accounts.count;
    NSInteger totalDBs = 0;
    for (WrappedAccountInfo *info in accounts) totalDBs += info.dbFiles.count;
    report.dbFilesFound = totalDBs;

    NSString *dictionaryWarning = nil;
    state.messageDictionary = WrappedLoadMessageDictionary(&dictionaryWarning);
    if (dictionaryWarning.length) WrappedAddWarning(state, dictionaryWarning);

    if (progress) progress(@"正在读取联系人…", 0.05);

    for (WrappedAccountInfo *account in accounts) {
        if (account.contactDB) WrappedLoadContactsFromDatabase(account.contactDB, contacts, tempDirs);
        if (account.sessionDB) WrappedLoadSessionNames(account.sessionDB, contacts, tempDirs);
    }
    /* The old layout kept a Friend table in MM.sqlite itself. */
    for (WrappedAccountInfo *account in accounts) {
        if (account.contactDB) continue;
        for (NSString *dbPath in account.dbFiles) {
            if ([dbPath.lastPathComponent isEqualToString:@"MM.sqlite"] && WrappedDatabaseKind(dbPath) == 0) {
                WrappedLoadContactsFromDatabase(dbPath, contacts, tempDirs);
                break;
            }
        }
    }

    if (accounts.count == 0 || totalDBs == 0) {
        WrappedAddWarning(state, @"没有找到微信聊天数据库（请确认已登录微信，并至少打开过一次聊天）");
    }

    NSInteger encryptedCount = 0;
    NSInteger failedOpenCount = 0;
    NSInteger doneDBs = 0;
    NSInteger totalChatTables = 0;

    for (WrappedAccountInfo *account in accounts) {
        for (NSString *dbPath in account.dbFiles) {
            if (cancelled && cancelled()) break;
            doneDBs++;
            int kind = WrappedDatabaseKind(dbPath);
            if (kind == 1) {
                encryptedCount++;
                if (progress) {
                    progress([NSString stringWithFormat:@"跳过加密数据库 %ld/%ld", (long)doneDBs, (long)totalDBs],
                             0.10 + 0.83 * (double)doneDBs / (double)MAX((NSInteger)1, totalDBs));
                }
                continue;
            }
            if (kind != 0) {
                failedOpenCount++;
                continue;
            }
            sqlite3 *db = WrappedOpenDB(dbPath, tempDirs);
            if (!db) {
                failedOpenCount++;
                continue;
            }
            report.dbFilesUsed++;
            NSArray<NSString *> *tables = WrappedTableNames(db);
            for (NSString *table in tables) {
                if (!WrappedIsChatTableName(table)) continue;
                if (cancelled && cancelled()) break;
                totalChatTables++;
                NSString *md5 = [[table substringFromIndex:5] lowercaseString];
                NSDictionary *info = contacts[md5];
                BOOL isGroup = [info[@"group"] boolValue];
                BOOL ok = WrappedScanChatTable(db, table, md5, isGroup, state, startTimestamp, endTimestamp);
                if (ok) report.chatTablesScanned++;
                else report.chatTablesFailed++;
                if (progress && (totalChatTables % 12 == 0)) {
                    progress([NSString stringWithFormat:@"扫描会话 %ld · 数据库 %ld/%ld", (long)report.chatTablesScanned, (long)doneDBs, (long)totalDBs],
                             0.10 + 0.83 * (double)doneDBs / (double)MAX((NSInteger)1, totalDBs));
                }
            }
            sqlite3_close(db);
            if (progress) {
                progress([NSString stringWithFormat:@"扫描数据库 %ld/%ld · 会话 %ld", (long)doneDBs, (long)totalDBs, (long)report.chatTablesScanned],
                         0.10 + 0.83 * (double)doneDBs / (double)MAX((NSInteger)1, totalDBs));
            }
            if (cancelled && cancelled()) break;
        }
        if (cancelled && cancelled()) break;
    }

    for (NSString *dir in tempDirs) {
        [[NSFileManager defaultManager] removeItemAtPath:dir error:nil];
    }

    if (encryptedCount > 0) {
        WrappedAddWarning(state, [NSString stringWithFormat:@"检测到 %ld 个加密数据库并已跳过。若微信开启了聊天记录加密，请先在微信设置中关闭后再重新统计。", (long)encryptedCount]);
    }
    if (failedOpenCount > 0) {
        WrappedAddWarning(state, [NSString stringWithFormat:@"有 %ld 个数据库读取失败，结果可能不完整。", (long)failedOpenCount]);
    }
    if (report.chatTablesFailed > 0) {
        WrappedAddWarning(state, [NSString stringWithFormat:@"有 %ld 个会话表读取失败，结果可能不完整。", (long)report.chatTablesFailed]);
    }
    if (report.dbFilesUsed > 0 && report.chatTablesScanned == 0) {
        WrappedAddWarning(state, @"已读取数据库，但没有发现 Chat_ 会话表，微信版本的结构可能发生了变化");
    }
    if (!state.firstMessage && report.totalMessages == 0) {
        /* Empty year is normal; the empty-state screen explains it. */
    }
    if (state->c->compressedFailed > 0) {
        WrappedAddWarning(state, [NSString stringWithFormat:@"有 %lld 条压缩消息解码失败，内容统计可能略少。", state->c->compressedFailed]);
    }
    if (!report.wordsCompleted) {
        WrappedAddWarning(state, @"热词统计基于前 15 万条文本消息，属于抽样统计");
    }

    if (progress) progress(@"正在生成报告…", 0.96);
    WrappedFinalizeReport(state, contacts);
    report.scanSeconds = [[NSDate date] timeIntervalSinceDate:started];
    report.generatedAt = NSDate.date.timeIntervalSince1970;
    if (progress) progress(@"完成", 1.0);
    return report;
}

#pragma mark - Probe

static NSString *WrappedProbeValue(sqlite3_stmt *stmt, int column, NSString *name)
{
    int type = sqlite3_column_type(stmt, column);
    if (type == SQLITE_NULL) return @"NULL";
    if ([name.lowercaseString containsString:@"message"]) {
        if (type == SQLITE_BLOB) {
            const uint8_t *bytes = sqlite3_column_blob(stmt, column);
            int count = sqlite3_column_bytes(stmt, column);
            NSMutableString *hex = [NSMutableString string];
            for (int i = 0; i < MIN(count, 8); i++) [hex appendFormat:@"%02x", bytes[i]];
            return [NSString stringWithFormat:@"BLOB len=%d head=%@ zstd=%@", count, hex, WrappedIsZstdFrame(bytes, (size_t)count) ? @"YES" : @"NO"];
        }
        int count = sqlite3_column_bytes(stmt, column);
        return [NSString stringWithFormat:@"TEXT len=%d", count];
    }
    if (type == SQLITE_INTEGER) return [@(sqlite3_column_int64(stmt, column)) stringValue];
    if (type == SQLITE_FLOAT) return [NSString stringWithFormat:@"%g", sqlite3_column_double(stmt, column)];
    if (type == SQLITE_BLOB) return [NSString stringWithFormat:@"BLOB len=%d", sqlite3_column_bytes(stmt, column)];
    NSString *text = WrappedTextAt(stmt, column);
    if (text.length > 90) text = [[text substringToIndex:90] stringByAppendingString:@"…"];
    return text;
}

+ (NSString *)probeText
{
    NSMutableString *out = [NSMutableString string];
    NSBundle *bundle = NSBundle.mainBundle;
    NSDictionary *info = bundle.infoDictionary;
    [out appendFormat:@"%@ %@ 诊断\n", WrappedName, WrappedVersionString];
    [out appendFormat:@"时间: %@\n", [NSDate date].description];
    [out appendFormat:@"设备: iPhone / iOS %@\n", UIDevice.currentDevice.systemVersion];
    [out appendFormat:@"微信: %@ (%@) / %@\n", info[@"CFBundleShortVersionString"] ?: @"?", info[@"CFBundleVersion"] ?: @"?", bundle.bundleIdentifier ?: @"?"];
    [out appendFormat:@"沙盒: %@\n", NSHomeDirectory()];
    [out appendFormat:@"Bundle: %@\n\n", bundle.bundlePath];

    /* MsgDict */
    NSString *dictPath = WrappedMessageDictPath();
    [out appendFormat:@"[MsgDict]\npath: %@\n", dictPath.length ? dictPath : @"(未找到)"];
    NSData *encryptedDict = dictPath.length ? [NSData dataWithContentsOfFile:dictPath] : nil;
    if (encryptedDict.length > 0) {
        [out appendFormat:@"encrypted bytes: %lu\n", (unsigned long)encryptedDict.length];
        uint8_t *dict = NULL;
        size_t dictLength = 0;
        int ok = WrappedDecryptMessageDict(encryptedDict.bytes, encryptedDict.length, &dict, &dictLength);
        if (ok && dict) {
            NSData *dictData = [NSData dataWithBytesNoCopy:dict length:dictLength freeWhenDone:YES];
            [out appendFormat:@"decoded dictionary: %lu bytes, md5=%@, sha1=%@\n", (unsigned long)dictLength, WrappedMD5Data(dictData), @"(略)"];
        } else {
            [out appendString:@"decoded dictionary: FAILED\n"];
        }
    }
    [out appendString:@"\n"];

    NSMutableArray<WrappedAccountInfo *> *accounts = [NSMutableArray array];
    WrappedDiscoverAccounts(accounts);
    [out appendFormat:@"[Accounts] count=%lu\n", (unsigned long)accounts.count];
    for (WrappedAccountInfo *account in accounts) {
        [out appendFormat:@"\n-- %@\ncontact: %@\nsession: %@\n", account.root, account.contactDB ?: @"(无)", account.sessionDB ?: @"(无)"];
        for (NSString *dbPath in account.dbFiles) {
            NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:dbPath error:nil];
            long long size = [attrs[NSFileSize] longLongValue];
            int kind = WrappedDatabaseKind(dbPath);
            [out appendFormat:@"\nDB %@\nsize=%lld kind=%@ header=%@\n", dbPath.lastPathComponent, size,
             kind == 0 ? @"plain" : (kind == 1 ? @"encrypted/non-sqlite" : @"unreadable"),
             WrappedFileHeaderHex(dbPath, 16)];
            if (kind != 0) continue;
            sqlite3 *db = WrappedOpenDB(dbPath, nil);
            if (!db) { [out appendString:@"open: FAILED\n"]; continue; }
            NSArray<NSString *> *tables = WrappedTableNames(db);
            NSMutableArray<NSString *> *chatTables = [NSMutableArray array];
            for (NSString *name in tables) if (WrappedIsChatTableName(name)) [chatTables addObject:name];
            [out appendFormat:@"tables: %lu (chat=%lu)\n", (unsigned long)tables.count, (unsigned long)chatTables.count];
            NSArray<NSString *> *sampleTables = chatTables.count > 3 ? [chatTables subarrayWithRange:NSMakeRange(0, 3)] : chatTables;
            for (NSString *table in sampleTables) {
                NSArray<NSString *> *columns = WrappedTableColumns(db, table);
                [out appendFormat:@"  %@ columns: %@\n", table, [columns componentsJoinedByString:@", "]];
                NSString *sql = [NSString stringWithFormat:@"SELECT * FROM %@ ORDER BY %@ DESC LIMIT 1",
                                 WrappedQuotedIdentifier(table),
                                 WrappedQuotedIdentifier(WrappedFindColumn(columns, @[@"MesLocalID"]) ?: @"rowid")];
                sqlite3_stmt *stmt = NULL;
                if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) == SQLITE_OK) {
                    if (sqlite3_step(stmt) == SQLITE_ROW) {
                        NSMutableArray<NSString *> *pairs = [NSMutableArray array];
                        int count = sqlite3_column_count(stmt);
                        for (int i = 0; i < count; i++) {
                            const char *rawName = sqlite3_column_name(stmt, i);
                            NSString *name = rawName ? [NSString stringWithUTF8String:rawName] : @"?";
                            [pairs addObject:[NSString stringWithFormat:@"%@=%@", name, WrappedProbeValue(stmt, i, name)]];
                        }
                        [out appendFormat:@"    sample: %@\n", [pairs componentsJoinedByString:@", "]];
                    }
                    sqlite3_finalize(stmt);
                }
                NSString *markerColumn = WrappedFindColumn(columns, @[@"WCDB_CT_Message"]);
                if (markerColumn) {
                    NSString *markerSQL = [NSString stringWithFormat:@"SELECT %@ FROM %@ ORDER BY %@ DESC LIMIT 8",
                                           WrappedQuotedIdentifier(markerColumn), WrappedQuotedIdentifier(table),
                                           WrappedQuotedIdentifier(WrappedFindColumn(columns, @[@"MesLocalID"]) ?: @"rowid")];
                    NSArray<NSString *> *markers = WrappedQueryStrings(db, markerSQL);
                    [out appendFormat:@"    WCDB_CT_Message sample: %@\n", [markers componentsJoinedByString:@", "]];
                }
            }
            sqlite3_close(db);
        }
        if (account.contactDB) {
            NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:account.contactDB error:nil];
            [out appendFormat:@"\nContact DB %@\nsize=%@ kind=%@\n", account.contactDB.lastPathComponent,
             attrs[NSFileSize] ?: @"?", @(WrappedDatabaseKind(account.contactDB))];
            if (WrappedDatabaseKind(account.contactDB) == 0) {
                sqlite3 *db = WrappedOpenDB(account.contactDB, nil);
                if (db) {
                    NSArray<NSString *> *tables = WrappedTableNames(db);
                    [out appendFormat:@"tables: %@\n", [tables componentsJoinedByString:@", "]];
                    for (NSString *table in @[@"Friend", @"OpenIMContact", @"Contact"]) {
                        if (![tables containsObject:table]) continue;
                        [out appendFormat:@"  %@ columns: %@\n", table, [WrappedTableColumns(db, table) componentsJoinedByString:@", "]];
                        NSArray *count = WrappedQueryStrings(db, [NSString stringWithFormat:@"SELECT COUNT(*) FROM %@", WrappedQuotedIdentifier(table)]);
                        [out appendFormat:@"  %@ rows: %@\n", table, count.firstObject ?: @"?"];
                    }
                    sqlite3_close(db);
                }
            }
        }
    }
    [out appendString:@"\n[Runtime]\n"];
    unsigned int classCount = objc_getClassList(NULL, 0);
    if (classCount > 0) {
        Class *classes = (Class *)malloc(sizeof(Class) * classCount);
        if (classes) {
            classCount = objc_getClassList(classes, (int)classCount);
            NSMutableArray<NSString *> *hits = [NSMutableArray array];
            for (unsigned int i = 0; i < classCount; i++) {
                const char *name = class_getName(classes[i]);
                if (!name) continue;
                NSString *string = [NSString stringWithUTF8String:name];
                if ([string.lowercaseString containsString:@"wcdb"] || [string.lowercaseString containsString:@"sqlcipher"]) {
                    [hits addObject:string];
                    if (hits.count >= 30) break;
                }
            }
            free(classes);
            [out appendFormat:@"WCDB-like classes: %@\n", hits.count ? [hits componentsJoinedByString:@", "] : @"(none)"];
        }
    }
    return out.copy;
}

+ (NSString *)probePath
{
    return [WrappedCacheDirectory() stringByAppendingPathComponent:@"probe.txt"];
}

@end
