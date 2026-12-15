//! 取件信息抽取：把 OCR 出来的一坨文字收敛成「取件码 + 驿站」。
//!
//! 一成不变的事实：OCR 文本永远脏。行序会乱、码中间会插空格、全角半角混用、
//! 手机号/运单号/日期跟取件码长得一模一样。所以这里的策略是
//! 「结构特征先分类，关键词再打分」，宁可少给，也不给错。

/// 一眼就能确认是取件码的词
const STRONG_KEYWORDS: &[&str] = &[
    "取件码", "取货码", "提货码", "取件凭证", "取件口令", "领取码", "取件编号",
];

/// 出现在同一行就基本可以否掉候选的词
const NEGATIVE_KEYWORDS: &[&str] = &[
    "运单号", "订单号", "快递单号", "手机号", "联系电话", "尾号", "验证码", "已过期", "已取件",
];

/// 出现这些词说明这一行跟取件有关，但不足以确认
const CONTEXT_KEYWORDS: &[&str] = &[
    "取件", "驿站", "快递", "快递柜", "自提", "柜机", "凭码", "扫码",
];

const STATION_MARKS: &[&str] = &[
    "驿站", "快递柜", "自提柜", "智能柜", "服务点", "服务中心", "快递超市",
    "代收点", "便利店", "驿站店", "收发室", "邮政局", "营业厅", "菜鸟", "丰巢",
];

/// 这些行是营销/客服/操作提示，不是驿站名
const STATION_BLOCKLIST: &[&str] = &[
    "客服", "热线", "下载", "扫码", "关注", "公众号", "小程序", "营业时间",
    "服务时间", "隐私", "协议", "理赔", "投诉", "安装", "注册", "登录", "点击",
];

const BRANDS: &[(&str, &str)] = &[
    ("丰巢", "丰巢智能柜"),
    ("菜鸟", "菜鸟驿站"),
    ("京东", "京东物流"),
    ("顺丰", "顺丰速运"),
    ("中通", "中通快递"),
    ("圆通", "圆通速递"),
    ("申通", "申通快递"),
    ("韵达", "韵达快递"),
    ("极兔", "极兔速递"),
    ("邮政", "中国邮政"),
    ("EMS", "中国邮政"),
    ("德邦", "德邦快递"),
    ("兔喜", "兔喜生活"),
    ("妈妈", "妈妈驿站"),
    ("百世", "百世快递"),
    ("天天", "天天快递"),
    ("宅急送", "宅急送"),
];

#[derive(Debug, Clone, PartialEq)]
pub struct Candidate {
    pub code: String,
    pub station: Option<String>,
    pub carrier: Option<String>,
    pub confidence: f32,
    pub line: usize,
}

#[derive(Debug, Clone, Default)]
pub struct Report {
    pub codes: Vec<Candidate>,
    pub stations: Vec<String>,
    pub lines: usize,
}

/// 入口：原始 OCR 文本 -> 结构化结果
pub fn parse(text: &str) -> Report {
    let lines = normalize(text);
    if lines.is_empty() {
        return Report::default();
    }

    let stations = extract_stations(&lines);
    let carrier = detect_carrier(&lines.join("\n"));

    let mut raw: Vec<Candidate> = Vec::new();
    for (idx, line) in lines.iter().enumerate() {
        for run in code_runs(line) {
            let Some((code, base)) = classify(&run) else { continue };

            let same_line_strong = contains_any(line, STRONG_KEYWORDS);
            let nearby_strong = window(&lines, idx, 1).iter().any(|l| contains_any(l, STRONG_KEYWORDS));
            let nearby_context = window(&lines, idx, 1).iter().any(|l| contains_any(l, CONTEXT_KEYWORDS));
            let negative = contains_any(line, NEGATIVE_KEYWORDS);

            // 纯数字的长串（6~10 位）结构和短信发送号码一模一样，只看形状分不清，
            // 没有「取件码」字样就别当码：10690000 这种端口号常常跟着通知一起被 OCR 到。
            let bare_numeric = !code.contains('-')
                && code.len() >= 6
                && code.bytes().all(|b| b.is_ascii_digit());
            if bare_numeric && !same_line_strong && !previous_is_code_label(&lines, idx) {
                continue;
            }

            let mut score = base;
            if same_line_strong {
                score += 0.30;
            } else if nearby_strong {
                score += 0.10;
            }
            if nearby_context {
                score += 0.06;
            }
            if negative {
                score -= 0.40;
            }
            // 既没有取件码字样，也没有快递语境：多半是页面上的数字噪声
            if !nearby_strong && !nearby_context {
                score *= 0.45;
            }

            let station = match_station(&stations, idx, line);
            if station.is_some() {
                score += 0.08;
            }
            score = score.clamp(0.0, 0.99);

            if score < 0.42 {
                continue;
            }
            raw.push(Candidate {
                code,
                station,
                carrier: carrier.clone(),
                confidence: (score * 100.0).round() / 100.0,
                line: idx,
            });
        }
    }

    // 同一个码可能被 OCR 抓到多次：保留分最高的那条，顺带补全驿站/承运商
    raw.sort_by(|a, b| b.confidence.partial_cmp(&a.confidence).unwrap_or(std::cmp::Ordering::Equal));
    let mut codes: Vec<Candidate> = Vec::new();
    for cand in raw {
        if let Some(hit) = codes.iter_mut().find(|c| c.code == cand.code) {
            if hit.station.is_none() {
                hit.station = cand.station;
            }
            continue;
        }
        if codes.len() >= 5 {
            break;
        }
        codes.push(cand);
    }

    Report {
        codes,
        stations: stations.into_iter().map(|(_, name, _)| name).collect(),
        lines: lines.len(),
    }
}

/// 「取件码」单独一行、码在下一行，是截图里最常见的版式
fn previous_is_code_label(lines: &[String], idx: usize) -> bool {
    if idx == 0 {
        return false;
    }
    let prev = lines[idx - 1]
        .trim()
        .trim_end_matches(|c: char| c == ':' || c == '：' || c.is_whitespace());
    const LABELS: &[&str] = &["取件码", "取货码", "提货码", "领取码", "取件编号", "取件号"];
    LABELS.contains(&prev)
}

/// 全角转半角、压掉码里的幽灵空格、统一各种破折号
fn normalize(text: &str) -> Vec<String> {
    let mut lines = Vec::new();
    for raw in text.lines() {
        let mut mapped = String::with_capacity(raw.len());
        for ch in raw.chars() {
            let c = match ch {
                '\u{FF01}'..='\u{FF5E}' => char::from_u32(ch as u32 - 0xFEE0).unwrap_or(ch),
                '\u{3000}' => ' ',
                '\u{200B}'..='\u{200D}' | '\u{FEFF}' | '\u{00A0}' => continue,
                '—' | '–' | '−' | '﹣' | 'ー' => '-',
                c => c,
            };
            mapped.push(c);
        }
        let collapsed = collapse_code_spaces(&mapped);
        let trimmed = collapsed.trim();
        if !trimmed.is_empty() {
            lines.push(trimmed.to_string());
        }
    }
    lines
}

/// "27 - 2 - 0143" / "27- 2-0143" -> "27-2-0143"，但不动中文和英文单词之间的空格
fn collapse_code_spaces(line: &str) -> String {
    let chars: Vec<char> = line.chars().collect();
    let mut out = String::with_capacity(line.len());
    for (i, &ch) in chars.iter().enumerate() {
        if ch == ' ' {
            let prev = out.chars().last().unwrap_or(' ');
            let next = chars.get(i + 1).copied().unwrap_or(' ');
            let codeish = |c: char| c.is_ascii_digit() || c == '-';
            if codeish(prev) && codeish(next) {
                continue;
            }
        }
        out.push(ch);
    }
    out
}

/// 切出「可能构成码」的字符连续段
fn code_runs(line: &str) -> Vec<String> {
    let mut runs = Vec::new();
    let mut cur = String::new();
    for ch in line.chars() {
        if ch.is_ascii_alphanumeric() || ch == '-' {
            cur.push(ch);
        } else if !cur.is_empty() {
            runs.push(std::mem::take(&mut cur));
        }
    }
    if !cur.is_empty() {
        runs.push(cur);
    }
    runs
}

/// 结构判定：(规范化后的码, 基础置信分)
fn classify(run: &str) -> Option<(String, f32)> {
    let r = run.trim_matches('-');
    if r.is_empty() || r.len() > 18 {
        return None;
    }
    let parts: Vec<&str> = r.split('-').collect();
    if parts.iter().any(|p| p.is_empty()) {
        return None;
    }
    let all_digits = parts.iter().all(|p| p.bytes().all(|b| b.is_ascii_digit()));

    if all_digits {
        return match parts.len() {
            // 27-2-0143 ：驿站货架码，最典型
            3 => {
                let (a, b, c) = (parts[0], parts[1], parts[2]);
                if a.len() == 4 || c.len() == 4 && a.len() == 4 {
                    return None; // 2026-01-0001 这类单号/日期
                }
                let ok = a.len() <= 3
                    && b.len() <= 3
                    && (3..=4).contains(&c.len())
                    && (a.len() + b.len()) >= 2;
                ok.then(|| (format!("{a}-{b}-{c}"), 0.55))
            }
            // 8-2456 / 12-3096 / 2-74820（菜鸟驿站短信里的两段码，尾部会有 5 位）
            2 => {
                if parts[0].len() == 4 {
                    return None;
                }
                let ok = parts[0].len() <= 3 && (2..=5).contains(&parts[1].len());
                ok.then(|| (r.to_string(), 0.34))
            }
            // 12345678 ：丰巢数字码
            1 => {
                let d = parts[0];
                let ok = (6..=10).contains(&d.len());
                // 11 位 1 开头当成手机号
                let phone = d.len() == 11 && d.starts_with('1');
                (ok && !phone).then(|| (d.to_string(), 0.30))
            }
            _ => None,
        };
    }

    // 含字母的码，例如 A12-3-4567 / SF1234567890
    let digits = r.bytes().filter(|b| b.is_ascii_digit()).count();
    let letters = r.bytes().filter(|b| b.is_ascii_alphabetic()).count();
    if digits >= 4 && letters >= 1 && parts.len() <= 4 {
        return Some((r.to_uppercase(), 0.26));
    }
    None
}

fn contains_any(haystack: &str, needles: &[&str]) -> bool {
    needles.iter().any(|n| haystack.contains(n))
}

fn window(lines: &[String], idx: usize, radius: usize) -> &[String] {
    let start = idx.saturating_sub(radius);
    let end = (idx + radius + 1).min(lines.len());
    &lines[start..end]
}

/// 判断一行是不是「驿站名/柜机名」。
///
/// 光认 STATION_MARKS 不够——很多站点名叫「杭州西湖区文三路118号店」，
/// 一个标记词都没有。所以补一条形状规则：以 店/柜/站/点/中心/超市 收尾，
/// 且带行政区或门牌特征。宁可漏，也别把「菜鸟驿站app下载」认成站点。
fn is_station_line(line: &str) -> bool {
    if contains_any(line, STATION_BLOCKLIST) {
        return false;
    }
    if contains_any(line, STATION_MARKS) {
        return true;
    }
    let tail_ok = ["店", "柜", "站", "点", "中心", "超市"]
        .iter()
        .any(|t| line.ends_with(t));
    let addr_ok = contains_any(line, &["省", "市", "区", "县", "路", "街", "号", "小区", "大厦", "广场", "村", "镇"]);
    tail_ok && addr_ok && line.chars().filter(|c| is_cjk(*c)).count() >= 4
}

/// 收集驿站候选项：(行号, 名字, 站点可信分)
fn extract_stations(lines: &[String]) -> Vec<(usize, String, f32)> {
    let mut out = Vec::new();
    for (idx, line) in lines.iter().enumerate() {
        if !is_station_line(line) {
            continue;
        }
        let Some(name) = clean_station(line) else { continue };

        let mut score = 0.3;
        if name.ends_with('店') || name.ends_with("驿站") || name.ends_with('柜') || name.ends_with('点') {
            score += 0.3;
        }
        if contains_any(&name, &["省", "市", "区", "县", "路", "街", "号", "小区", "大厦", "广场"]) {
            score += 0.2;
        }
        if contains_any(&name, &["菜鸟", "丰巢", "京东", "顺丰", "中通", "圆通", "申通", "韵达", "极兔"]) {
            score += 0.15;
        }
        out.push((idx, name, score));
    }
    out.sort_by(|a, b| b.2.partial_cmp(&a.2).unwrap_or(std::cmp::Ordering::Equal));
    out
}

fn clean_station(line: &str) -> Option<String> {
    let mut body = line.trim();

    // 从「取件码」开始的部分不是站点名
    if let Some(pos) = body.find("取件码").or_else(|| body.find("取货码")).or_else(|| body.find("提货码")) {
        body = &body[..pos];
    }
    const LABELS: &[&str] = &[
        "取件地址:", "取件地址：", "取件地点:", "取件地点：", "驿站名称:", "驿站:", "驿站：",
        "站点:", "站点：", "地址:", "地址：", "门店:", "门店：", "位置:", "位置：", "柜机:",
    ];
    for label in LABELS {
        if let Some(rest) = body.strip_prefix(label) {
            body = rest;
            break;
        }
    }
    let body = body
        .trim_matches(|c: char| c.is_whitespace() || "，,。;；、|/·-".contains(c))
        .trim();

    let cjk = body.chars().filter(|c| is_cjk(*c)).count();
    if cjk < 2 || body.chars().count() > 40 {
        return None;
    }
    // 纯取件码/纯数字不算站点
    if body.chars().all(|c| c.is_ascii_digit() || c == '-') {
        return None;
    }
    Some(body.to_string())
}

/// 短信/公众号推送常把点名塞在句子中间：
/// 「【兔喜生活】您有包裹已到达白马尊邸店，取件码为22-4-5109，地址:…」。
/// 整行既不以「店」收尾，也不含 STATION_MARKS，靠「到达 + 门店形态的短句」捞出来。
fn inline_station(line: &str) -> Option<String> {
    const TAILS: &[&str] = &["店", "驿站", "服务点", "快递柜", "智能柜", "柜", "站", "自提点", "超市", "服务中心"];
    const VERBS: &[&str] = &["已到达", "已送达", "已经到达", "到达", "送达", "已到", "存放于", "存放在", "存放", "位于", "在"];

    // 整句里得有「包裹到了某处」的语义，否则不猜
    if !contains_any(line, &["到达", "送达", "已到", "存放", "代收", "驿站", "快递柜", "自提", "服务点", "门店", "超市"]) {
        return None;
    }

    for seg in split_segments(line) {
        let mut body = seg.trim();
        if body.is_empty() {
            continue;
        }
        // 去掉开头的【品牌】标记
        if body.starts_with('【') {
            if let Some(end) = body.find('】') {
                body = body[end + '】'.len_utf8()..].trim();
            }
        }
        // 砍掉「您有包裹已到达」这类叙述，只留点名
        for verb in VERBS {
            if let Some(pos) = body.rfind(verb) {
                let rest = body[pos + verb.len()..].trim();
                if !rest.is_empty() {
                    body = rest;
                    break;
                }
            }
        }
        let trimmed = body.trim_matches(|c: char| c.is_whitespace() || "，,。;；、|/·:：".contains(c));
        if trimmed.chars().count() < 2 || trimmed.chars().count() > 20 {
            continue;
        }
        if contains_any(trimmed, STATION_BLOCKLIST) {
            continue;
        }
        if !TAILS.iter().any(|t| trimmed.ends_with(t)) {
            continue;
        }
        let cjk = trimmed.chars().filter(|c| is_cjk(*c)).count();
        if cjk < 2 {
            continue;
        }
        // 别把「27米」这种地址里的数字串当成点名
        if trimmed.chars().filter(|c| c.is_ascii_digit()).count() > 6 {
            continue;
        }
        // 「杭州市西湖区三墩镇白马尊邸店」——行政区划在前，点名在后，砍到最后一个区划之后
        let trimmed = trim_admin_prefix(trimmed);
        if !TAILS.iter().any(|t| trimmed.ends_with(t)) {
            continue;
        }
        return Some(trimmed);
    }
    None
}

/// 把点名前面串着的行政区划砍掉：杭州市西湖区三墩镇白马尊邸店 → 白马尊邸店
fn trim_admin_prefix(name: &str) -> String {
    const MARKS: &[&str] = &["街道", "镇", "乡", "区", "县", "市", "路", "街", "道", "苑", "园"];
    const TAILS: &[&str] = &["店", "驿站", "服务点", "快递柜", "智能柜", "柜", "站", "自提点", "超市", "服务中心"];
    for mark in MARKS {
        if let Some(pos) = name.rfind(mark) {
            let rest = name[pos + mark.len()..].trim();
            let count = rest.chars().count();
            if (3..=14).contains(&count)
                && rest.chars().filter(|c| is_cjk(*c)).count() >= 2
                && TAILS.iter().any(|t| rest.ends_with(t))
            {
                return rest.to_string();
            }
        }
    }
    name.to_string()
}

/// 按标点和「取件码/地址」这类结构性词切句，给 inline_station 用。
fn split_segments(line: &str) -> Vec<String> {
    const CUTS: &[char] = &['，', ',', '。', ';', '；', '、', '|', '/', '!', '！', '?', '？', ':', '：'];
    const CUT_WORDS: &[&str] = &["取件码", "取货码", "提货码", "领取码", "地址", "请于", "营业", "联系"];

    let mut out = Vec::new();
    let mut cur = String::new();
    for ch in line.chars() {
        if CUTS.contains(&ch) {
            out.push(std::mem::take(&mut cur));
            continue;
        }
        cur.push(ch);
        // 结构性词一出现就断句，词本身不留在段里
        if let Some(word) = CUT_WORDS.iter().find(|w| cur.ends_with(**w)) {
            let keep = cur.len() - word.len();
            let head = cur[..keep].trim().to_string();
            out.push(head);
            cur.clear();
        }
    }
    if !cur.trim().is_empty() {
        out.push(cur);
    }
    out
}

fn is_cjk(c: char) -> bool {
    matches!(c as u32, 0x4E00..=0x9FFF)
}

fn match_station(stations: &[(usize, String, f32)], idx: usize, line: &str) -> Option<String> {
    if is_station_line(line) {
        if let Some(name) = clean_station(line) {
            return Some(name);
        }
    }
    if let Some(name) = inline_station(line) {
        return Some(name);
    }
    let mut best: Option<(&String, f32)> = None;
    for (sidx, name, score) in stations {
        let distance = sidx.abs_diff(idx);
        let proximity = match distance {
            0 => 1.0,
            1..=2 => 0.6,
            3..=5 => 0.3,
            _ => 0.1,
        };
        let total = score * proximity;
        if total < 0.25 {
            continue;
        }
        if best.map(|(_, b)| total > b).unwrap_or(true) {
            best = Some((name, total));
        }
    }
    best.map(|(name, _)| name.clone())
}

fn detect_carrier(text: &str) -> Option<String> {
    BRANDS
        .iter()
        .filter(|(key, _)| text.contains(key))
        .max_by_key(|(key, _)| key.chars().count())
        .map(|(_, display)| display.to_string())
}

//MARK: - JSON

pub fn to_json(report: &Report) -> String {
    let mut out = String::with_capacity(512);
    out.push_str("{\"ok\":true");
    out.push_str(&format!(",\"lines\":{}", report.lines));
    out.push_str(",\"codes\":[");
    for (i, c) in report.codes.iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        out.push_str("{\"code\":");
        push_str(&mut out, &c.code);
        out.push_str(",\"station\":");
        match &c.station {
            Some(s) => push_str(&mut out, s),
            None => out.push_str("null"),
        }
        out.push_str(",\"carrier\":");
        match &c.carrier {
            Some(s) => push_str(&mut out, s),
            None => out.push_str("null"),
        }
        out.push_str(&format!(",\"confidence\":{:.2}", c.confidence));
        out.push_str(&format!(",\"line\":{}}}", c.line));
    }
    out.push_str("],\"stations\":[");
    for (i, s) in report.stations.iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        push_str(&mut out, s);
    }
    out.push_str("]}");
    out
}

fn push_str(out: &mut String, value: &str) {
    out.push('"');
    for ch in value.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cainiao_shelf_code() {
        let ocr = "菜鸟驿站\n杭州西湖区文三路118号店\n取件码\n27-2-0143\n请于 21:00 前取件";
        let report = parse(ocr);
        assert_eq!(report.codes.len(), 1, "{:?}", report.codes);
        assert_eq!(report.codes[0].code, "27-2-0143");
        assert_eq!(report.codes[0].station.as_deref(), Some("杭州西湖区文三路118号店"));
        assert_eq!(report.codes[0].carrier.as_deref(), Some("菜鸟驿站"));
    }

    #[test]
    fn fengchao_numeric_code() {
        let ocr = "丰巢智能柜\n取件码：83671290\n柜机：A栋1单元\n运单号：SF13800138000";
        let report = parse(ocr);
        assert!(report.codes.iter().any(|c| c.code == "83671290"), "{:?}", report.codes);
    }

    #[test]
    fn noise_phone_and_order_number() {
        let ocr = "订单号 2026101412345678\n联系电话 13800138000\n取件码 9-3-2071";
        let report = parse(ocr);
        assert_eq!(report.codes.len(), 1, "{:?}", report.codes);
        assert_eq!(report.codes[0].code, "9-3-2071");
    }

    #[test]
    fn fullwidth_and_spaced_code() {
        let ocr = "取件码：８ － １ － ２０４５";
        let report = parse(ocr);
        assert_eq!(report.codes.first().map(|c| c.code.as_str()), Some("8-1-2045"), "{:?}", report.codes);
    }

    #[test]
    fn multiple_codes_dedup() {
        let ocr = "全部取件码\n27-2-0143\n27-2-0143\n11-1-0233\n取件码 27-2-0143";
        let report = parse(ocr);
        let codes: Vec<_> = report.codes.iter().map(|c| c.code.as_str()).collect();
        assert_eq!(codes, vec!["27-2-0143", "11-1-0233"], "{:?}", report.codes);
    }

    /// 短信原文：站点点名在句子中间，品牌在【】里，后面还跟着一长串地址。
    #[test]
    fn tuxi_sms_inline_station() {
        let ocr = "【兔喜生活】您有包裹已到达白马尊邸店，取件码为22-4-5109，地址:墩池路金禹社区附近27米白马尊邸16-1商铺";
        let report = parse(ocr);
        assert_eq!(report.codes.len(), 1, "{:?}", report.codes);
        let c = &report.codes[0];
        assert_eq!(c.code, "22-4-5109");
        assert_eq!(c.carrier.as_deref(), Some("兔喜生活"));
        assert_eq!(c.station.as_deref(), Some("白马尊邸店"), "{:?}", report.stations);
    }

    /// 菜鸟短信：两段码尾部 5 位（2-74820），点名前面还串着区镇地址。
    #[test]
    fn cainiao_sms_two_part_code() {
        let ocr = "【菜鸟驿站】您有2个包裹在杭州市西湖区三墩镇白马尊邸店，取件码2-74820等，请到站扫码亮灯取件";
        let report = parse(ocr);
        assert_eq!(report.codes.len(), 1, "{:?}", report.codes);
        let c = &report.codes[0];
        assert_eq!(c.code, "2-74820");
        assert_eq!(c.carrier.as_deref(), Some("菜鸟驿站"));
        assert_eq!(c.station.as_deref(), Some("白马尊邸店"), "{:?}", report.stations);
    }

    /// 短信顶部的「信息 / 10690000」是发送方抬头，别当成丰巢码收进来。
    #[test]
    fn sender_number_is_not_a_code() {
        let ocr = "信息\n10690000\n【菜鸟驿站】您有2个包裹在杭州市西湖区三墩镇白马尊邸店，取件码2-74820等，请到站扫码亮灯取件";
        let report = parse(ocr);
        let codes: Vec<_> = report.codes.iter().map(|c| c.code.as_str()).collect();
        assert_eq!(codes, vec!["2-74820"], "{:?}", report.codes);
    }

    /// 「取件码」单独一行、码在下一行，这种版式仍然要认
    #[test]
    fn numeric_code_under_label_line() {
        let ocr = "丰巢智能柜\n取件码\n83671290";
        let report = parse(ocr);
        assert!(report.codes.iter().any(|c| c.code == "83671290"), "{:?}", report.codes);
    }


    #[test]
    fn json_is_wellformed() {
        let report = parse("取件码 27-2-0143\n杭州西湖区文三路118号店");
        let json = to_json(&report);
        assert!(json.starts_with('{') && json.ends_with('}'));
        assert!(json.contains("\"code\":\"27-2-0143\""));
        assert!(!json.contains("null},"));
    }

    #[test]
    fn empty_input() {
        assert!(parse("").codes.is_empty());
        assert!(parse("   \n\n").codes.is_empty());
    }
}
