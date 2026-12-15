import AppIntents
import UIKit

/// 快捷指令链路里被调用的那一步：文本进 → 取件码上岛。
///
/// `openAppWhenRun = false` 是有意的：按操作按钮时不该弹出 App，
/// 后台跑完 Intent、直接更新灵动岛，体验才像「物理按键」。
struct PinPickupCodeIntent: AppIntent {
    static let title: LocalizedStringResource = "钉住取件码"
    static let description = IntentDescription(
        "从识屏文本中提取快递取件码，钉到灵动岛与锁屏",
        categoryName: "取件"
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "识别文本", description: "截屏后 OCR 得到的文字；留空则读取剪贴板")
    var text: String?

    static var parameterSummary: some ParameterSummary {
        Summary("钉住 \(\.$text)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let raw: String = await MainActor.run {
            if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return text
            }
            return UIPasteboard.general.string ?? ""
        }

        let parsed = await PickupStore.shared.ingest(ocrText: raw)

        guard let first = parsed.first else {
            return .result(dialog: "没认出取件码。先停在取件码页面，再按操作按钮。")
        }
        if let station = first.station, !station.isEmpty {
            return .result(dialog: "已钉上 \(first.code)，\(station)")
        }
        return .result(dialog: "已钉上 \(first.code)")
    }
}

/// 让 Siri / 搜索里也能直接说「用取件码钉住」
struct PickupShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PinPickupCodeIntent(),
            phrases: [
                "用 \(.applicationName) 钉住取件码",
                "\(.applicationName) 把取件码钉到岛上"
            ],
            shortTitle: "钉住取件码",
            systemImageName: "shippingbox"
        )
        // 操作按钮那条更常用：自己截屏自己认字，快捷指令里只放「截屏 + 识屏取件码」两步
        AppShortcut(
            intent: ScanPickupCodeIntent(),
            phrases: [
                "用 \(.applicationName) 识屏取件码",
                "\(.applicationName) 扫一下取件码"
            ],
            shortTitle: "识屏取件码",
            systemImageName: "text.viewfinder"
        )
    }
}
