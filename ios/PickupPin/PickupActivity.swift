import ActivityKit
import Foundation

/// 灵动岛生命周期。
///
/// `Activity.request` 默认只允许 App 在前台调用；后台起岛唯一的正规口子是
/// App Intent 遵循 `LiveActivityIntent`（见 `ScanPickupCodeIntent`）。
/// 少了这层声明，快捷指令里跑完只会得到 ActivityAuthorizationError.visibility
/// （「Target is not foreground」），界面上看不出任何异常——数据进去了，岛是空的。
@MainActor
final class PickupActivity {
    static let shared = PickupActivity()
    private init() {}

    /// 上一次 sync 的结果，用来把「为什么岛上没东西」如实告诉用户
    enum Outcome: Equatable {
        case idle
        case started
        case updated
        case cleared
        case disabled
        case failed(String)
    }

    private(set) var lastOutcome: Outcome = .idle

    private func finish(_ outcome: Outcome) -> Outcome {
        lastOutcome = outcome
        return outcome
    }

    /// 手动收走岛上的卡片
    func stop() async {
        for activity in Activity<PickupActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

#if DEBUG
    /// 模拟器专用：用一条带 alert 的更新把岛短暂展开。
    /// 长按岛要看窗口是否在最前，改版式时用它截真实展开态更省事。
    func flashAlertForPreview() async {
        guard let active = Activity<PickupActivityAttributes>.activities
            .first(where: { $0.activityState == .active }) else { return }
        let content = ActivityContent(state: active.content.state, staleDate: nil)
        await active.update(
            content,
            alertConfiguration: AlertConfiguration(
                title: "取件噜",
                body: LocalizedStringResource(stringLiteral: active.content.state.primaryCode),
                sound: .default
            )
        )
    }
#endif

    @discardableResult
    func sync(_ items: [PickupItem]) async -> Outcome {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return finish(.disabled) }

        let running = Activity<PickupActivityAttributes>.activities

        guard let primary = items.first else {
            for activity in running {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return finish(.cleared)
        }

        let state = PickupActivityAttributes.ContentState(
            primaryCode: primary.code,
            station: primary.stationDisplay,
            carrier: primary.carrierDisplay,
            totalCount: items.count,
            updatedAt: .now
        )
        // 8 小时是 Live Activity 的系统上限，过了就由系统收走，不硬撑
        let staleDate = Calendar.current.date(byAdding: .hour, value: 8, to: .now)
        let content = ActivityContent(state: state, staleDate: staleDate)

        if let existing = running.first(where: { $0.activityState == .active }) {
            await existing.update(content)
            return finish(.updated)
        } else {
            // 重装 App 时系统会收走旧的 Live Activity，但它可能还留在
            // Activity.activities 里。对着一个已结束的活动 update 是静默无效的，
            // 岛上就一直空着 —— 先清干净再新建。
            for zombie in running {
                await zombie.end(nil, dismissalPolicy: .immediate)
            }
            do {
                _ = try Activity.request(
                    attributes: PickupActivityAttributes(sessionId: UUID().uuidString),
                    content: content,
                    pushType: nil
                )
                return finish(.started)
            } catch {
                print("[PickupActivity] request failed: \(error)")
                let reason: String
                switch error {
                case ActivityAuthorizationError.denied:
                    reason = "设置里关掉了取件噜的实时活动"
                case ActivityAuthorizationError.visibility:
                    reason = "系统只允许前台起岛"
                case ActivityAuthorizationError.attributesTooLarge:
                    reason = "卡片内容超过系统上限"
                default:
                    reason = error.localizedDescription
                }
                return finish(.failed(reason))
            }
        }
    }
}
