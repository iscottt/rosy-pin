import Foundation
import Observation

/// 取件码仓库。落盘用 UserDefaults 就够：数据量是「几条字符串」，
/// 上 SwiftData 属于拿大炮打蚊子，还会给扩展进程加一堆模型迁移的心智负担。
@MainActor
@Observable
final class PickupStore {
    static let shared = PickupStore()

    private(set) var items: [PickupItem] = []
    private(set) var lastNote: String?
    /// 最近一次识别到的原始文本，出问题时能直接在界面上核对
    private(set) var lastRawText: String = ""

    /// 本机主人
    var me = "我"

    private let storageKey = "pickup.items.v2"
    private let legacyKeys = ["pickup.items.v1"]
    private let defaults = UserDefaults.standard

    init() {
        load()
    }

    // MARK: 分区

    var pendingItems: [PickupItem] { items.filter { $0.status == .pending } }
    var takenItems: [PickupItem] { items.filter { $0.status == .taken } }

    var takenThisMonth: Int {
        let calendar = Calendar.current
        return takenItems.filter {
            guard let at = $0.takenAt else { return false }
            return calendar.isDate(at, equalTo: .now, toGranularity: .month)
        }.count
    }

    var takenTotal: Int { takenItems.count }

    /// 周均：最近 28 天的取件量 / 4，别拿注册至今的长尾去拉平均数
    var weeklyAverage: Double {
        let from = Calendar.current.date(byAdding: .day, value: -28, to: .now) ?? .distantPast
        let recent = takenItems.filter { ($0.takenAt ?? $0.createdAt) >= from }.count
        return Double(recent) / 4
    }

    /// 最常用的驿站/快递品牌，统计卡第四格用
    var favoriteBrand: String {
        let brands = takenItems.map { BrandStyle.of(carrier: $0.carrier, station: $0.station).title }
        guard !brands.isEmpty else { return "—" }
        let counts = Dictionary(brands.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.max { $0.value < $1.value }?.key ?? "—"
    }

    /// 最近 n 个月每月的取件量，统计页曲线用
    func monthlyCounts(months: Int = 6) -> [(month: Date, count: Int)] {
        let calendar = Calendar.current
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: .now)) ?? .now
        return (0..<months).reversed().compactMap { offset -> (Date, Int)? in
            guard let month = calendar.date(byAdding: .month, value: -offset, to: start) else { return nil }
            let count = takenItems.filter { item in
                let at = item.takenAt ?? item.createdAt
                return calendar.isDate(at, equalTo: month, toGranularity: .month)
            }.count
            return (month, count)
        }
    }

    // MARK: 写入

    /// 识别并合并，返回本次新识别出的条目
    /// - Parameter silentWhenEmpty: 剪贴板自动识别走的路径。剪贴板里大多是无关文字，
    ///   没认出码时不该改状态行，也不该覆盖「原文」，否则一启动就顶掉上次的真结果。
    @discardableResult
    func ingest(ocrText: String, silentWhenEmpty: Bool = false) async -> [PickupItem] {
        let parsed = PickupOCR.parse(ocrText)
        guard !parsed.isEmpty else {
            guard !silentWhenEmpty else { return [] }
            lastRawText = ocrText
            lastNote = ocrText.isEmpty ? "没拿到文字，检查一下快捷指令的「提取文本」" : "没认出取件码，换个措辞再截一次"
            return []
        }
        lastRawText = ocrText
        merge(parsed)
        lastNote = "识别到 \(parsed.count) 个取件码"
        await PickupActivity.shared.sync(pendingItems)
        return parsed
    }

    /// 手动添加一条
    func add(_ item: PickupItem) async {
        merge([item])
        lastNote = "已添加 \(item.code)"
        await PickupActivity.shared.sync(pendingItems)
    }

    /// 只在完全空库时灌演示数据，模拟器截图用
    func seedIfEmpty(_ seeded: [PickupItem]) {
        guard items.isEmpty else { return }
        items = seeded.sorted { $0.createdAt > $1.createdAt }
        persist()
    }

    func markTaken(_ item: PickupItem) async {
        guard let index = items.firstIndex(where: { $0.matches(item) }) else { return }
        items[index].status = .taken
        items[index].takenAt = .now
        persist()
        await PickupActivity.shared.sync(pendingItems)
    }

    func markPending(_ item: PickupItem) async {
        guard let index = items.firstIndex(where: { $0.matches(item) }) else { return }
        items[index].status = .pending
        items[index].takenAt = nil
        persist()
        await PickupActivity.shared.sync(pendingItems)
    }

    func remove(_ item: PickupItem) async {
        items.removeAll { $0.matches(item) }
        persist()
        await PickupActivity.shared.sync(pendingItems)
    }

    func clear() async {
        items.removeAll()
        persist()
        lastNote = "已清空"
        await PickupActivity.shared.sync(pendingItems)
    }

    /// 把某条提到第一位：灵动岛永远展示第一条待取
    func promote(_ item: PickupItem) async {
        guard let index = items.firstIndex(where: { $0.matches(item) }) else { return }
        var updated = items[index]
        updated.createdAt = .now
        items.remove(at: index)
        items.insert(updated, at: 0)
        persist()
        await PickupActivity.shared.sync(pendingItems)
    }

    // MARK: 私有

    private func merge(_ incoming: [PickupItem]) {
        var merged = items
        for candidate in incoming {
            if let index = merged.firstIndex(where: { $0.matches(candidate) }) {
                // 已有条目缺驿站名时用新的补上，否则保留先到的那份
                if (merged[index].station ?? "").isEmpty {
                    merged[index] = candidate
                }
            } else {
                merged.append(candidate)
            }
        }
        merged.sort { $0.createdAt > $1.createdAt }
        items = Array(merged.prefix(50))
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func load() {
        // 先读 v2，读不到再迁移 v1
        var data = defaults.data(forKey: storageKey)
        if data == nil {
            for key in legacyKeys {
                if let legacy = defaults.data(forKey: key) {
                    data = legacy
                    break
                }
            }
        }
        guard let data,
              let decoded = try? JSONDecoder().decode([PickupItem].self, from: data) else { return }
        items = decoded
    }
}
