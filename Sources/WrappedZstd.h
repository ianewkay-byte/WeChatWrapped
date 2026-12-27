#ifndef WrappedZstd_h
#define WrappedZstd_h

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Decompresses a single zstd frame. `dict` may be NULL/0 for plain frames.
/// Returns a malloc'ed buffer the caller must free, or NULL on failure.
uint8_t *WrappedZstdDecompress(const uint8_t *src,
                               size_t srcLen,
                               const uint8_t *dict,
                               size_t dictLen,
                               size_t maxOut,
                               size_t *outLen);

/// Decrypts WeChat's MsgDict.zstd:
/// AES-256-CBC(key = ascii(hex(md5("WCKey"))), iv = 0) -> zstd frame -> dictionary bytes.
/// Returns 1 on success and stores a malloc'ed dictionary in `outDict`.
int WrappedDecryptMessageDict(const uint8_t *encrypted,
                              size_t encLen,
                              uint8_t **outDict,
                              size_t *outLen);

#ifdef __cplusplus
}
#endif

#endif
