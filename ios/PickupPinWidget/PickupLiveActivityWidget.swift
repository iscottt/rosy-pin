import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PickupPinWidgetBundle: WidgetBundle {
    var body: some Widget {
        PickupLiveActivityWidget()
    }
}

/// 灵动岛 + 锁屏横幅。
///
/// 展开态重排：左边是这家快递的品牌图，标题压驿站名，右上角「全部取件码」胶囊，
/// 虚线下面把码拉满宽度——用户是站在驿站货架前抬腕看它，码的字号优先。
struct PickupLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PickupActivityAttributes.self) { context in
            LockScreenCard(state: context.state)
                // iOS 26 的锁屏实时活动外面已经是系统那层液态玻璃，
                // 这里只给一点很淡的压暗，别再加一张自己的实底卡片。
                .activityBackgroundTint(Color.black.opacity(0.34))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "pickuppin://all"))
        } dynamicIsland: { context in
            DynamicIsland {
                // 展开态：左侧品牌图，右侧品牌名 / 驿站名 / 虚线 / 大码 + 标记已取件。
                DynamicIslandExpandedRegion(.bottom) {
                    IslandExpandedDetail(card: context.state.card)
                }
            } compactLeading: {
                BrandMark(
                    carrier: context.state.carrier,
                    station: context.state.station,
                    size: 20
                )
            } compactTrailing: {
                Text(context.state.primaryCode)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(PickupStyle.tape)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } minimal: {
                BrandMark(
                    carrier: context.state.carrier,
                    station: context.state.station,
                    size: 18
                )
            }
            .widgetURL(URL(string: "pickuppin://all")!)
            .keylineTint(PickupStyle.tape)
        }
    }
}

/// 锁屏横幅：内容直接坐在系统那层液态玻璃上，自己不再铺底——
/// 铺了就是「玻璃里套一张深色卡」，两层圆角互相打架。
struct LockScreenCard: View {
    var state: PickupActivityAttributes.ContentState

    var body: some View {
        PickupCardView(model: state.card, boxSize: 46)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
    }
}
