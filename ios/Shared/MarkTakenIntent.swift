import AppIntents
import Foundation

/// 灵动岛上的「标记已取件」。
///
/// 用 `LiveActivityIntent` 而不是普通 AppIntent：这个协议保证点击后跑在 **App 自己的进程**里，
/// 于是能直接改 App 的 UserDefaults，不需要再拉一个 App Group（那要证书）。
/// 这里只负责把「哪个码被点了」发出来，真正的改状态交给 App 里的 PickupStore。
struct MarkTakenIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "标记已取件"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "取件码")
    var code: String

    init() {}

    init(code: String) {
        self.code = code
    }

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .pickupMarkTakenRequested, object: code)
        return .result()
    }
}

extension Notification.Name {
    static let pickupMarkTakenRequested = Notification.Name("pickup.markTakenRequested")
}
