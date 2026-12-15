#ifndef PICKUP_CORE_H
#define PICKUP_CORE_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// 解析一段 OCR 文本，返回堆分配的 UTF-8 JSON（NUL 结尾）。
/// 返回值必须交给 pcr_free 释放；NULL 表示参数非法或分配失败。
char *pcr_parse_ocr(const char *text, size_t len);

/// 释放 pcr_parse_ocr 返回的字符串。
void pcr_free(char *json);

/// 解析核心版本号，静态字符串，不要释放。
const char *pcr_version(void);

#ifdef __cplusplus
}
#endif

#endif /* PICKUP_CORE_H */
