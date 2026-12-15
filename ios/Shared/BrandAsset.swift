import SwiftUI

/// 品牌图映射：App 与灵动岛共用一份。
///
/// 卡片左上角要贴的是「哪家快递」的真实图标，App 进程和 Widget 扩展都得认同一张图，
/// 所以这张表放在 Shared 里。（`DesignSystem.BrandStyle` 里的颜色/文字兜底与这里保持一致。）
enum PickupBrandAsset {
    static func of(carrier: String?, station: String?) -> String? {
        let raw = ((carrier ?? "") + " " + (station ?? "")).uppercased()
        if raw.contains("丰巢") { return "brand-hive" }
        if raw.contains("菜鸟") { return "brand-cainiao" }
        if raw.contains("妈妈") { return "brand-mama" }
        if raw.contains("兔喜") { return "brand-tuxi" }
        if raw.contains("顺丰") || raw.contains("SF") { return "brand-sf" }
        if raw.contains("京东") || raw.contains("JDL") { return "brand-jd" }
        if raw.contains("中通") || raw.contains("ZTO") { return "brand-zto" }
        if raw.contains("圆通") || raw.contains("YTO") { return "brand-yto" }
        if raw.contains("申通") || raw.contains("STO") { return "brand-sto" }
        if raw.contains("韵达") || raw.contains("YUNDA") { return "brand-yunda" }
        if raw.contains("极兔") || raw.contains("J&T") { return "brand-jitu" }
        if raw.contains("德邦") || raw.contains("DEPPON") { return "brand-deppon" }
        if raw.contains("百世") || raw.contains("BEST") { return "brand-best" }
        if raw.contains("邮政") || raw.contains("EMS") { return "brand-post" }
        return nil
    }
}

/// 方形品牌块：品牌图贴满圆角方块；认不出品牌就只贴纸箱图，不铺底色也不描边。
/// 灵动岛里也在用它，所以不能依赖 App 目标里的 BrandStyle。
struct BrandMark: View {
    var carrier: String?
    var station: String?
    var size: CGFloat

    private var asset: String? { PickupBrandAsset.of(carrier: carrier, station: station) }

    var body: some View {
        Group {
            if let asset {
                Image(asset)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(.rect(cornerRadius: size * 0.26, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                            .strokeBorder(.white.opacity(0.14), lineWidth: 0.5)
                    )
            } else {
                // 认不出品牌：纸箱图自己带阴影，直接浮在卡片上，不要底和边框
                Image("brand-unknown")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}
