import AppIntents
import Foundation
import UniformTypeIdentifiers

/// 操作按钮的「一键识屏」：快捷指令负责截屏，App 负责认字。
///
/// 用法：设置 → 操作按钮 → 快捷指令 → 新建一条两步的指令：
///   1) 截屏   2) 识屏取件码（把截屏拖进「截图」框）
/// `openAppWhenRun = false`，全程后台跑完直接更新灵动岛，屏幕不会跳到 App。
///
/// 为什么要把图接进来而不是去相册翻：系统的「截屏」动作只是把图当成变量往下传，
/// 并不保证存进相册，靠相册兜底常常一张都找不到。走参数这条路不需要任何相册权限。
///
/// 还必须遵循 `LiveActivityIntent`：只有它能让 App 在后台（快捷指令里）调
/// `Activity.request` 起岛；普通 AppIntent 后台起岛会抛 visibility 错误，
/// 结果就是"数据进去了、岛上是空的"。
struct ScanPickupCodeIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "识屏取件码"
    static let description = IntentDescription(
        "识别传进来的截图，把取件码钉到灵动岛与锁屏",
        categoryName: "取件"
    )
    static var openAppWhenRun: Bool = false

    /// 上一步「截屏」的结果；没接线时留空，退回相册里最近一张截图
    @Parameter(
        title: "截图",
        description: "把上一步「截屏」的结果拖到这里",
        supportedContentTypes: [.image]
    )
    var screenshot: IntentFile?

    static var parameterSummary: some ParameterSummary {
        Summary("把 \(\.$screenshot) 里的取件码钉上岛")
    }

    /// 同一张截图被反复送进来时，别每次都当成新件
    private static let lastAssetKey = "scan.lastAssetId"

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let capture: ScreenshotScanner.Capture
        do {
            if let data = screenshot?.data, !data.isEmpty {
                capture = try await ScreenshotScanner.recognize(imageData: data)
            } else {
                capture = try await ScreenshotScanner.latestScreenshot()
            }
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

        let code = first.station.map { "\(first.code)，\($0)" } ?? first.code

        // 岛上到底有没有东西，按真实结果说话，别一律报"已钉上"
        let outcome = await PickupActivity.shared.lastOutcome
        switch outcome {
        case .started:
            return .result(dialog: "已钉上 \(code)")
        case .updated:
            return .result(dialog: alreadyScanned ? "又看到 \(code)" : "已更新 \(code)")
        case .disabled:
            return .result(dialog: "已识别 \(code)，但实时活动被关了：设置 → 取件噜 → 实时活动，打开后再按一次")
        case .failed(let reason):
            return .result(dialog: "已识别 \(code)，但没上岛（\(reason)），打开取件噜会自动补上")
        case .idle, .cleared:
            return .result(dialog: "已识别 \(code)，岛上没有可显示的内容")
        }
    }
}
