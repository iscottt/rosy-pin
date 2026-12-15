import Foundation
import PickupCore

// MARK: - 状态与类型

enum PickupStatus: String, Codable, CaseIterable, Hashable {
    case pending, taken, expired

    var label: String {
        switch self {
        case .pending: return "待取"
        case .taken: return "已取"
        case .expired: return "已过期"
        }
    }
}

enum PickupKind: String, Codable, CaseIterable, Hashable {
    case parcel, meal, ticket

    var label: String {
        switch self {
        case .parcel: return "快递"
        case .meal: return "取餐"
        case .ticket: return "电影票"
        }
    }

    var symbol: String {
        switch self {
        case .parcel: return "shippingbox.fill"
        case .meal: return "fork.knife"
        case .ticket: return "ticket.fill"
        }
    }
}

// MARK: - 模型

/// 一条取件信息。`code` 是唯一标识的一部分：同一驿站同一码视为同一条。
struct PickupItem: Codable, Identifiable, Hashable {
    var code: String
    var station: String?
    var carrier: String?
    var confidence: Double
    var createdAt: Date
    var status: PickupStatus
    var kind: PickupKind
    /// 归属人：默认「我」
    var owner: String
    var takenAt: Date?
    /// 快递柜柜号，例如「A 区 03 号柜」
    var cabinet: String?
    var note: String?

    init(
        code: String,
        station: String? = nil,
        carrier: String? = nil,
        confidence: Double = 1,
        createdAt: Date = .now,
        status: PickupStatus = .pending,
        kind: PickupKind = .parcel,
        owner: String = "我",
        takenAt: Date? = nil,
        cabinet: String? = nil,
        note: String? = nil
    ) {
        self.code = code
        self.station = station
        self.carrier = carrier
        self.confidence = confidence
        self.createdAt = createdAt
        self.status = status
        self.kind = kind
        self.owner = owner
        self.takenAt = takenAt
        self.cabinet = cabinet
        self.note = note
    }

    /// 身份 = 码 + 归一化后的驿站名。
    ///
    /// 只按码去重会在「同一站点两次识别、OCR 空格不一样」时炸出重复条目；
    /// 只按码不去管站点，又会把两个站点相同的码并成一条。
    /// 所以站点名先摘掉所有空白再参与比较。
    var id: String { "\(code)#\(stationKey)" }

    private var stationKey: String {
        guard let station else { return "" }
        return station.filter { !$0.isWhitespace }
    }

    /// 没有站点信息时，同码视为同一条（提示语通常就在码旁边，先占位，后面再补全）
    func matches(_ other: PickupItem) -> Bool {
        code == other.code && (stationKey.isEmpty || other.stationKey.isEmpty || stationKey == other.stationKey)
    }

    /// 灵动岛里给驿站名留的空间很小，先截断再用省略号
    var stationDisplay: String {
        guard let station, !station.isEmpty else { return "未知驿站" }
        return station
    }

    var carrierDisplay: String {
        guard let carrier, !carrier.isEmpty else { return "快递" }
        return carrier
    }

    // MARK: 老数据兼容

    private enum CodingKeys: String, CodingKey {
        case code, station, carrier, confidence, createdAt
        case status, kind, owner, takenAt, cabinet, note
    }

    /// 第一版只存了 code/station/carrier/confidence/createdAt，
    /// 升级后这些老条目要能读出来，缺的字段一律走默认值。
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decode(String.self, forKey: .code)
        station = try c.decodeIfPresent(String.self, forKey: .station)
        carrier = try c.decodeIfPresent(String.self, forKey: .carrier)
        confidence = try c.decodeIfPresent(Double.self, forKey: .confidence) ?? 1
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        status = try c.decodeIfPresent(PickupStatus.self, forKey: .status) ?? .pending
        kind = try c.decodeIfPresent(PickupKind.self, forKey: .kind) ?? .parcel
        owner = try c.decodeIfPresent(String.self, forKey: .owner) ?? "我"
        takenAt = try c.decodeIfPresent(Date.self, forKey: .takenAt)
        cabinet = try c.decodeIfPresent(String.self, forKey: .cabinet)
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }
}

// MARK: - Rust 返回的原始结构

struct PickupReport: Decodable {
    let ok: Bool
    let codes: [Candidate]
    let stations: [String]

    struct Candidate: Decodable {
        let code: String
        let station: String?
        let carrier: String?
        let confidence: Double
    }
}

// MARK: - OCR 文本 -> 取件信息

enum PickupOCR {
    /// 调用 Rust 核心解析。失败时返回空数组，绝不抛错——
    /// 快捷指令链路里抛错等于用户按了操作按钮什么也没发生。
    static func parse(_ raw: String) -> [PickupItem] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let bytes = Array(trimmed.utf8)
        let json: String? = bytes.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return nil }
            let pointer = UnsafeRawPointer(base).assumingMemoryBound(to: CChar.self)
            guard let out = pcr_parse_ocr(pointer, buffer.count) else { return nil }
            defer { pcr_free(out) }
            return String(cString: out)
        }

        guard let json, let data = json.data(using: .utf8) else { return [] }
        guard let report = try? JSONDecoder().decode(PickupReport.self, from: data) else { return [] }

        let kind = detectKind(trimmed)
        return report.codes.map {
            PickupItem(
                code: $0.code,
                station: $0.station,
                carrier: $0.carrier,
                confidence: $0.confidence,
                kind: kind
            )
        }
    }

    /// 取餐码、电影票兑换码和快递码在结构上没差别，只能靠上下文词判断
    private static func detectKind(_ text: String) -> PickupKind {
        if text.contains("电影") || text.contains("观影") || text.contains("兑换码") { return .ticket }
        if text.contains("取餐") || text.contains("餐品") || text.contains("外卖") || text.contains("奶茶") { return .meal }
        return .parcel
    }

    /// 驿站名里常见的「柜号」单独拎出来，详情和锁屏能少挤一行
    static func cabinet(in text: String) -> String? {
        let pattern = #"([A-Za-z0-9]{0,2}\s*区\s*)?\d{1,2}\s*号柜"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let r = Range(match.range, in: text) else { return nil }
        return String(text[r]).trimmingCharacters(in: .whitespaces)
    }

    static var coreVersion: String {
        String(cString: pcr_version())
    }
}
