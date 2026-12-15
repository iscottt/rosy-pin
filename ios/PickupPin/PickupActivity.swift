import ActivityKit
import Foundation

/// 灵动岛生命周期。
///
/// 一个细节：`Activity.request` 只允许在 App 处于前台或由用户操作触发的
/// AppIntent 里调用。快捷指令把 AppIntent 拉到后台运行属于后者，所以
/// 「按一下操作按钮 → 岛上升起取件码」这条链路不需要先把 App 亮出来。
@MainActor
final class PickupActivity {
    static let shared = PickupActivity()
    private init() {}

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

    func sync(_ items: [PickupItem]) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let running = Activity<PickupActivityAttributes>.activities

        guard let primary = items.first else {
            for activity in running {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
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
            } catch {
                // 常见原因：设置里关了实时活动、或用户把该 App 的实时活动禁了
                print("[PickupActivity] request failed: \(error)")
            }
        }
    }
}
