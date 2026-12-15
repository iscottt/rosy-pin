import ActivityKit
import Foundation

/// 灵动岛只认 ActivityAttributes 里带的东西，所以驿站名、总数都得塞进 ContentState。
/// 不做 App Group 共享存储：Live Activity 是系统代渲染的快照，
/// 状态跟着 activity 走就行，省掉一个需要证书的 entitlement。
struct PickupActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var primaryCode: String
        var station: String
        var carrier: String
        var totalCount: Int
        var updatedAt: Date
    }

    var sessionId: String
}

extension PickupActivityAttributes.ContentState {
    /// 岛上左上角那行字：认不出快递时退成「快递」
    var carrierDisplay: String {
        let trimmed = carrier.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "快递" : trimmed
    }

    var card: PickupCardModel {
        PickupCardModel(
            primaryCode: primaryCode,
            station: station,
            carrier: carrier,
            totalCount: totalCount,
            title: carrierDisplay
        )
    }
}
