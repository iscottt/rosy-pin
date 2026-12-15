//! iOS 侧唯一入口：一个 C 函数进，一段 JSON 出。
//!
//! 为什么走 C ABI 而不是 UniFFI / swift-bridge：
//! 这里只有「字符串进、字符串出」一个动作，手写 4 行 FFI 比引入一套代码生成
//! 工具链便宜得多，也更容易在崩溃时定位。跨语言边界只允许 JSON 一种格式，
//! 未来要加字段，Swift 侧加个 Decodable 属性就够，不用重新生成绑定。

mod parser;

use std::ffi::{c_char, CString};
use std::panic::{catch_unwind, AssertUnwindSafe};

static VERSION: &[u8] = b"0.1.0\0";
static EMPTY_REPORT: &str = r#"{"ok":false,"lines":0,"codes":[],"stations":[]}"#;

/// 解析 OCR 文本，返回堆分配的 UTF-8 JSON，调用方必须用 `pcr_free` 释放。
///
/// - `text`: 非 NUL 结尾也可，长度由 `len` 决定
/// - 返回 NULL 表示参数非法或内存分配失败
#[no_mangle]
pub extern "C" fn pcr_parse_ocr(text: *const c_char, len: usize) -> *mut c_char {
    if text.is_null() || len == 0 {
        return to_c_string(EMPTY_REPORT);
    }
    // SAFETY: 调用方保证 text..text+len 是有效可读区间（Swift 侧来自 Array.withUnsafeBufferPointer）
    let bytes = unsafe { std::slice::from_raw_parts(text as *const u8, len) };
    let input = String::from_utf8_lossy(bytes);

    // panic 绝不能穿过 FFI 边界，否则整个 App 直接 terminate
    let json = catch_unwind(AssertUnwindSafe(|| {
        let report = parser::parse(&input);
        parser::to_json(&report)
    }))
    .unwrap_or_else(|_| EMPTY_REPORT.to_string());

    to_c_string(&json)
}

/// 释放 `pcr_parse_ocr` 返回的字符串
#[no_mangle]
pub extern "C" fn pcr_free(json: *mut c_char) {
    if json.is_null() {
        return;
    }
    // SAFETY: 只释放本模块用 CString::into_raw 泄漏出去的指针
    unsafe { drop(CString::from_raw(json)) };
}

/// 解析核心版本号（静态字符串，不要释放）
#[no_mangle]
pub extern "C" fn pcr_version() -> *const c_char {
    VERSION.as_ptr() as *const c_char
}

fn to_c_string(s: &str) -> *mut c_char {
    CString::new(s)
        .map(|c| c.into_raw())
        .unwrap_or(std::ptr::null_mut())
}

/// 便于在 Rust 侧自测的便捷包装
pub fn parse_json(text: &str) -> String {
    parser::to_json(&parser::parse(text))
}

#[cfg(test)]
mod ffi_tests {
    use super::*;
    use std::ffi::CStr;

    #[test]
    fn roundtrip_through_c_abi() {
        let raw = "菜鸟驿站\n取件码 27-2-0143";
        let c = CString::new(raw).unwrap();
        let out = pcr_parse_ocr(c.as_ptr(), raw.len());
        assert!(!out.is_null());
        let json = unsafe { CStr::from_ptr(out) }.to_str().unwrap().to_string();
        pcr_free(out);
        assert!(json.contains("27-2-0143"), "{json}");
    }

    #[test]
    fn null_input_is_safe() {
        let out = pcr_parse_ocr(std::ptr::null(), 0);
        assert!(!out.is_null());
        let json = unsafe { CStr::from_ptr(out) }.to_str().unwrap().to_string();
        pcr_free(out);
        assert!(json.contains("\"ok\":false"));
    }

    #[test]
    fn version_is_present() {
        let v = unsafe { CStr::from_ptr(pcr_version()) }.to_str().unwrap();
        assert_eq!(v, "0.1.0");
    }
}
