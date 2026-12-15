import SwiftUI

/// 卡片要展示的最小字段集。
///
/// 刻意不直接吃 `ContentState`：这层视图要同时被 Live Activity、预览渲染器
/// 和 macOS 出图脚本复用，绑死 ActivityKit 的话后两者都用不了。
struct PickupCardModel {
    var primaryCode: String
    var station: String
    var carrier: String
    var totalCount: Int
    /// 卡片抬头。以前写死「快递取件码」，现在直接显示品牌名（菜鸟驿站 / 兔喜生活…），
    /// 用户一眼就知道自己在哪家驿站取。
    var title: String = ""
}

/// 锁屏横幅 / 展开态共用的卡片本体：
/// 左边是这家快递的品牌图，标题 + 驿站名，右上「全部取件码」，虚线，超大取件码。
struct PickupCardView: View {
    var model: PickupCardModel
    var compact: Bool = false
    /// 品牌图边长。锁屏横幅上系统那层玻璃自带内边距，这块要收一点，
    /// 否则标题下面会空出一大条，把取件码压到卡片中下部。
    var boxSize: CGFloat = 58

    private var gutter: CGFloat { boxSize + 14 }
    private var codeFont: CGFloat { compact ? 26 : 32 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                BrandMark(carrier: model.carrier, station: model.station, size: boxSize)

                VStack(alignment: .leading, spacing: 3) {
                    Text(model.title.isEmpty ? "快递取件码" : model.title)
                        .font(.system(size: compact ? 14 : 15, weight: .semibold))
                        .foregroundStyle(PickupStyle.paper)
                    Text(model.station)
                        .font(.system(size: compact ? 12 : 13))
                        .foregroundStyle(PickupStyle.subtle)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.top, 2)

                Spacer(minLength: 6)

                AllCodesPill(count: model.totalCount)
                    .padding(.top, 1)
            }

            DashedRule()
                .padding(.leading, gutter)
                .padding(.top, compact ? 6 : 8)

            Text(model.primaryCode)
                .font(.system(size: codeFont, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .kerning(0.6)
                .foregroundStyle(PickupStyle.paper)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.leading, gutter)
                .padding(.top, compact ? 3 : 4)
                .accessibilityLabel("取件码 \(model.primaryCode)")
        }
    }
}

/// 右上角胶囊：轻点直接拉起 App 的全部取件码
struct AllCodesPill: View {
    var count: Int
    /// 灵动岛展开态横向空间很窄，这里收字号与内边距，并锁死单行，
    /// 否则中文会一个词掰成两行竖着排。
    var compact: Bool = false

    var body: some View {
        Link(destination: URL(string: "pickuppin://all")!) {
            HStack(spacing: compact ? 3 : 4) {
                Text("全部取件码")
                    .font(.system(size: compact ? 11 : 12, weight: .medium))
                    .lineLimit(1)
                if count > 1 {
                    Text("\(count)")
                        .font(.system(size: compact ? 10 : 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(PickupStyle.tape)
                }
            }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(PickupStyle.paper)
            .glassPill(dense: compact)
        }
        .buttonStyle(.plain)
    }
}

#Preview("锁屏卡片") {
    ZStack {
        PickupStyle.pageGradient
        PickupCardView(
            model: .init(
                primaryCode: "27-2-0143",
                station: "杭州西湖区文三路 118 号店",
                carrier: "菜鸟驿站",
                totalCount: 3
            )
        )
        .padding(16)
        .background(PickupStyle.cardGradient, in: .rect(cornerRadius: 28))
        .padding(16)
    }
}
