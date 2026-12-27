#include "WrappedZstd.h"

#include <CommonCrypto/CommonCryptor.h>
#include <CommonCrypto/CommonDigest.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>

/*
 * Keep the bundled zstd decoder private to Wrapped.dylib. The host process may
 * already link another zstd build; hiding these symbols avoids interposition.
 */
#define ZSTDLIB_VISIBLE __attribute__((visibility("hidden")))
#define ZSTDLIB_HIDDEN __attribute__((visibility("hidden")))
#define ZSTDERRORLIB_VISIBLE __attribute__((visibility("hidden")))
#define FSE_PUBLIC_API __attribute__((visibility("hidden")))
#include "zstddeclib.c"

#define WRAPPED_ZSTD_MAGIC 0xFD2FB528U
#define WRAPPED_DICT_MAGIC 0xEC30A437U
#define WRAPPED_ZSTD_MAX_MESSAGE (4U * 1024U * 1024U)

static int WrappedIsZstdMagic(const uint8_t *bytes, size_t length)
{
    if (!bytes || length < 4) return 0;
    uint32_t magic = (uint32_t)bytes[0] |
                     ((uint32_t)bytes[1] << 8) |
                     ((uint32_t)bytes[2] << 16) |
                     ((uint32_t)bytes[3] << 24);
    return magic == WRAPPED_ZSTD_MAGIC;
}

static size_t WrappedTryDecompress(const uint8_t *src,
                                   size_t srcSize,
                                   const uint8_t *dict,
                                   size_t dictSize,
                                   uint8_t *dst,
                                   size_t dstCapacity)
{
    ZSTD_DCtx *dctx = ZSTD_createDCtx();
    if (!dctx) return (size_t)-1;
    size_t result;
    if (dict && dictSize > 0) {
        result = ZSTD_decompress_usingDict(dctx, dst, dstCapacity, src, srcSize, dict, dictSize);
    } else {
        result = ZSTD_decompressDCtx(dctx, dst, dstCapacity, src, srcSize);
    }
    ZSTD_freeDCtx(dctx);
    return result;
}

__attribute__((visibility("default")))
uint8_t *WrappedZstdDecompress(const uint8_t *src,
                               size_t srcLen,
                               const uint8_t *dict,
                               size_t dictLen,
                               size_t maxOut,
                               size_t *outLen)
{
    if (outLen) *outLen = 0;
    if (!src || srcLen < 4) return NULL;
    if (maxOut == 0) maxOut = WRAPPED_ZSTD_MAX_MESSAGE;

    size_t frameSize = ZSTD_findFrameCompressedSize(src, srcLen);
    if (ZSTD_isError(frameSize) || frameSize == 0) return NULL;
    if (frameSize > srcLen) frameSize = srcLen;

    unsigned long long contentSize = ZSTD_getFrameContentSize(src, frameSize);
    if (contentSize == ZSTD_CONTENTSIZE_ERROR) return NULL;

    size_t capacity;
    if (contentSize != ZSTD_CONTENTSIZE_UNKNOWN) {
        if (contentSize == 0) contentSize = 1;
        if (contentSize > maxOut) return NULL;
        capacity = (size_t)contentSize;
    } else {
        capacity = srcLen * 4 + 1024;
        if (capacity > maxOut) capacity = maxOut;
    }

    for (int attempt = 0; attempt < 24; attempt++) {
        uint8_t *buffer = (uint8_t *)malloc(capacity);
        if (!buffer) return NULL;
        size_t result = WrappedTryDecompress(src, frameSize, dict, dictLen, buffer, capacity);
        if (!ZSTD_isError(result)) {
            if (outLen) *outLen = result;
            return buffer;
        }
        free(buffer);
        ZSTD_ErrorCode code = ZSTD_getErrorCode(result);
        if (code != ZSTD_error_dstSize_tooSmall) return NULL;
        if (capacity >= maxOut) return NULL;
        size_t next = capacity * 2;
        if (next > maxOut) next = maxOut;
        if (next <= capacity) return NULL;
        capacity = next;
    }
    return NULL;
}

__attribute__((visibility("default")))
int WrappedDecryptMessageDict(const uint8_t *encrypted,
                              size_t encLen,
                              uint8_t **outDict,
                              size_t *outLen)
{
    if (outDict) *outDict = NULL;
    if (outLen) *outLen = 0;
    if (!encrypted || encLen < 16 || (encLen % 16) != 0) return 0;

    /* md5("WCKey") hex string (32 ASCII bytes) is the AES-256 key. */
    static const char *material = "WCKey";
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(material, (CC_LONG)strlen(material), digest);
    uint8_t key[33];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) {
        snprintf((char *)key + i * 2, 3, "%02x", digest[i]);
    }
    key[32] = 0;
    uint8_t iv[16] = {0};

    uint8_t *plain = (uint8_t *)malloc(encLen);
    if (!plain) return 0;
    size_t moved = 0;
    CCCryptorStatus status = CCCrypt(kCCDecrypt,
                                     kCCAlgorithmAES,
                                     0,
                                     key,
                                     kCCKeySizeAES256,
                                     iv,
                                     encrypted,
                                     encLen,
                                     plain,
                                     encLen,
                                     &moved);
    if (status != kCCSuccess || moved < 4) {
        free(plain);
        return 0;
    }

    size_t frameSize = ZSTD_findFrameCompressedSize(plain, moved);
    if (ZSTD_isError(frameSize) || frameSize == 0 || frameSize > moved) {
        frameSize = moved;
    }
    unsigned long long dictSize = ZSTD_getFrameContentSize(plain, frameSize);
    if (dictSize == ZSTD_CONTENTSIZE_ERROR || dictSize > 1024 * 1024) {
        free(plain);
        return 0;
    }
    size_t capacity = (dictSize == ZSTD_CONTENTSIZE_UNKNOWN || dictSize == 0)
                        ? (1024 * 1024)
                        : (size_t)dictSize;
    uint8_t *dict = NULL;
    size_t dictLength = 0;
    for (int attempt = 0; attempt < 16; attempt++) {
        uint8_t *buffer = (uint8_t *)malloc(capacity);
        if (!buffer) break;
        size_t result = WrappedTryDecompress(plain, frameSize, NULL, 0, buffer, capacity);
        if (!ZSTD_isError(result)) {
            dict = buffer;
            dictLength = result;
            break;
        }
        free(buffer);
        if (ZSTD_getErrorCode(result) != ZSTD_error_dstSize_tooSmall) break;
        if (capacity >= 1024 * 1024) break;
        capacity *= 2;
    }
    free(plain);
    if (!dict || dictLength < 1024) {
        free(dict);
        return 0;
    }
    if (dictLength < 4) {
        free(dict);
        return 0;
    }
    uint32_t magic = (uint32_t)dict[0] |
                     ((uint32_t)dict[1] << 8) |
                     ((uint32_t)dict[2] << 16) |
                     ((uint32_t)dict[3] << 24);
    if (magic != WRAPPED_DICT_MAGIC) {
        free(dict);
        return 0;
    }
    if (outDict) *outDict = dict;
    if (outLen) *outLen = dictLength;
    return 1;
}

/* Avoid "defined but not used" noise for the helper on some clang versions. */
__attribute__((unused))
static int WrappedZstdMagicCheck(const uint8_t *bytes, size_t length)
{
    return WrappedIsZstdMagic(bytes, length);
}
