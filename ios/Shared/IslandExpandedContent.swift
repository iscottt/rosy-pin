import SwiftUI

/// 灵动岛展开态：左边一块品牌图，右边品牌名 / 驿站名 / 虚线 / 大号取件码 + 「标记已取件」。
///
/// 版式照外卖类实时活动那张卡来：图占左侧一大块，右侧信息成一列，码用品牌橙、
/// 按钮是描边胶囊。整块放在 `DynamicIslandExpandedRegion(.bottom)`，
/// 从摄像头下方开始排，不再去贴传感器那一行。
struct IslandExpandedDetail: View {
    var card: PickupCardModel

    /// 参考图里的码是品牌橙，这里固定一个暖橙，和任何品牌图都不打架。
    private let codeTint = Color(red: 1.00, green: 0.55, blue: 0.16)

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            BrandMark(carrier: card.carrier, station: card.station, size: 80)

            VStack(alignment: .leading, spacing: 3) {
                Text(card.title.isEmpty ? card.carrier : card.title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(card.station)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                    .truncationMode(.tail)

                DashedRule()
                    .padding(.top, 4)
                    .padding(.bottom, 2)

                HStack(spacing: 8) {
                    Text(card.primaryCode)
                        .font(.system(size: 33, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .kerning(0.5)
                        .foregroundStyle(codeTint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)

                    Spacer(minLength: 4)

                    Button(intent: MarkTakenIntent(code: card.primaryCode)) {
                        Text("标记已取件")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13)
                            .frame(height: 32)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(.white.opacity(0.28), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 10)
    }
}

/// App 里 `-previewIsland` 用的整卡预览，和真岛同一份 `IslandExpandedDetail`。
struct IslandExpandedLayout: View {
    var card: PickupCardModel
    var simulateCameraRow: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if simulateCameraRow {
                Color.clear.frame(height: 26)
            }
            IslandExpandedDetail(card: card)
                .padding(.vertical, 6)
        }
    }
}
