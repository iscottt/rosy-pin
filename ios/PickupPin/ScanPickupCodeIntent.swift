import AppIntents
import Foundation

/// 操作按钮的「一键识屏」：不用在快捷指令里配「提取文本」，OCR 这一步放在 App 里做。
///
/// 用法：设置 → 操作按钮 → 快捷指令 → 新建一条只放两步的指令：
///   1) 截屏   2) 识屏取件码
/// `openAppWhenRun = false`，全程后台跑完直接更新灵动岛，屏幕不会跳到 App。
struct ScanPickupCodeIntent: AppIntent {
    static let title: LocalizedStringResource = "识屏取件码"
    static let description = IntentDescription(
        "读取刚截的那张截图，识别取件码并钉到灵动岛与锁屏",
        categoryName: "取件"
    )
    static var openAppWhenRun: Bool = false

    /// 同一条短信被反复截屏时，别每次都当成新件
    private static let lastAssetKey = "scan.lastAssetId"

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let capture: ScreenshotScanner.Capture
        do {
            capture = try await ScreenshotScanner.latestScreenshot()
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "识屏失败，再按一次试试。"
            return .result(dialog: "\(message)")
        }

        let store = PickupStore.shared
        let alreadyScanned = UserDefaults.standard.string(forKey: Self.lastAssetKey) == capture.identifier
        let parsed = await store.ingest(ocrText: capture.text)

        guard let first = parsed.first else {
            return .result(dialog: "截屏里没认出取件码，停在取件页面上再按一次。")
        }
        UserDefaults.standard.set(capture.identifier, forKey: Self.lastAssetKey)

        let head = alreadyScanned ? "又看到" : "已钉上"
        if let station = first.station, !station.isEmpty {
            return .result(dialog: "\(head) \(first.code)，\(station)")
        }
        return .result(dialog: "\(head) \(first.code)")
    }
}
