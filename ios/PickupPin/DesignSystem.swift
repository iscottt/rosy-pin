import SwiftUI

// MARK: - 品牌

/// 快递/驿站品牌色与徽标。参考 App 每张卡片左上角都有一个彩色小方块，
/// 取件时靠颜色一眼分辨去哪家店，比读文字快。
struct BrandStyle: Equatable {
    var title: String
    var color: Color
    /// 方块里的字或字母（没有品牌图时的兜底）
    var badge: String
    /// 品牌图（各家快递 App 图标），有图就直接贴图，不再用文字色块
    var asset: String?

    static func of(carrier: String?, station: String?) -> BrandStyle {
        let raw = ((carrier ?? "") + " " + (station ?? "")).uppercased()
        if raw.contains("丰巢") { return BrandStyle(title: "丰巢", color: Color(red: 0.93, green: 0.36, blue: 0.20), badge: "丰", asset: "brand-hive") }
        if raw.contains("菜鸟") { return BrandStyle(title: "菜鸟", color: Color(red: 0.15, green: 0.47, blue: 0.95), badge: "菜", asset: "brand-cainiao") }
        if raw.contains("妈妈") { return BrandStyle(title: "妈妈驿站", color: Color(red: 0.16, green: 0.60, blue: 0.42), badge: "妈", asset: "brand-mama") }
        if raw.contains("兔喜") { return BrandStyle(title: "兔喜生活", color: Color(red: 0.20, green: 0.29, blue: 0.78), badge: "兔", asset: "brand-tuxi") }
        if raw.contains("顺丰") || raw.contains("SF") { return BrandStyle(title: "顺丰", color: Color(red: 0.12, green: 0.12, blue: 0.13), badge: "SF", asset: "brand-sf") }
        if raw.contains("京东") || raw.contains("JDL") { return BrandStyle(title: "京东", color: Color(red: 0.85, green: 0.14, blue: 0.14), badge: "京", asset: "brand-jd") }
        if raw.contains("中通") || raw.contains("ZTO") { return BrandStyle(title: "中通", color: Color(red: 0.06, green: 0.31, blue: 0.65), badge: "中", asset: "brand-zto") }
        if raw.contains("圆通") || raw.contains("YTO") { return BrandStyle(title: "圆通", color: Color(red: 0.42, green: 0.24, blue: 0.72), badge: "圆", asset: "brand-yto") }
        if raw.contains("申通") || raw.contains("STO") { return BrandStyle(title: "申通", color: Color(red: 0.00, green: 0.62, blue: 0.36), badge: "申", asset: "brand-sto") }
        if raw.contains("韵达") || raw.contains("YUNDA") { return BrandStyle(title: "韵达", color: Color(red: 0.95, green: 0.45, blue: 0.08), badge: "韵", asset: "brand-yunda") }
        if raw.contains("极兔") || raw.contains("J&T") { return BrandStyle(title: "极兔", color: Color(red: 0.89, green: 0.10, blue: 0.20), badge: "极", asset: "brand-jitu") }
        if raw.contains("德邦") || raw.contains("DEPPON") { return BrandStyle(title: "德邦", color: Color(red: 0.00, green: 0.20, blue: 0.55), badge: "德", asset: "brand-deppon") }
        if raw.contains("百世") || raw.contains("BEST") { return BrandStyle(title: "百世", color: Color(red: 0.07, green: 0.16, blue: 0.38), badge: "百", asset: "brand-best") }
        if raw.contains("邮政") || raw.contains("EMS") { return BrandStyle(title: "中国邮政", color: Color(red: 0.00, green: 0.55, blue: 0.28), badge: "邮", asset: "brand-post") }
        return BrandStyle(title: carrier?.isEmpty == false ? carrier! : "快递", color: Color(red: 0.86, green: 0.65, blue: 0.28), badge: "递", asset: nil)
    }
}

extension PickupStyle {
    static let pending = Color(red: 0.24, green: 0.86, blue: 0.47)
    static let warn = Color(red: 0.98, green: 0.62, blue: 0.22)
    static let accentGreen = Color(red: 0.16, green: 0.85, blue: 0.45)
    static let blue = Color(red: 0.20, green: 0.50, blue: 0.98)
}

// MARK: - 背景

/// 参考 App 是近黑底 + 极淡的冷色渐变。玻璃在这层上才有东西可吃。
struct AppBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    private var accent: Color { AppSettings.shared.homeColor.color }

    private var isDark: Bool { scheme == .dark }

    var body: some View {
        ZStack {
            (isDark ? Color(red: 0.035, green: 0.039, blue: 0.055)
                    : Color(red: 0.965, green: 0.968, blue: 0.985))
            LinearGradient(
                colors: isDark
                    ? [
                        Color(red: 0.09, green: 0.12, blue: 0.26).opacity(0.85),
                        Color(red: 0.04, green: 0.05, blue: 0.09),
                        Color(red: 0.05, green: 0.05, blue: 0.07)
                    ]
                    : [
                        Color(red: 0.86, green: 0.90, blue: 1.0),
                        Color(red: 0.97, green: 0.97, blue: 0.99),
                        Color(red: 0.93, green: 0.94, blue: 0.97)
                    ],
                startPoint: .top,
                endPoint: .bottom
            )
            Circle()
                .fill(accent.opacity(isDark ? 0.20 : 0.16))
                .frame(width: 380, height: 380)
                .blur(radius: 110)
                .offset(x: -120, y: -320)
        }
        .ignoresSafeArea()
    }
}

/// 卡片材质：默认液态玻璃，开了「减弱玻璃效果」就退成实底
struct CardMaterial: ViewModifier {
    var cornerRadius: CGFloat = 28
    @State private var settings = AppSettings.shared

    func body(content: Content) -> some View {
        if settings.reduceGlass {
            content.plainCard(cornerRadius: cornerRadius)
        } else {
            content.glassCard(cornerRadius: cornerRadius)
        }
    }
}

// MARK: - 零件

struct BrandBadge: View {
    let style: BrandStyle
    var size: CGFloat = 26

    private var radius: CGFloat { size * 0.28 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }

    var body: some View {
        Group {
            if let asset = style.asset {
                Image(asset)
                    .resizable()
                    .scaledToFill()
            } else {
                // 认不出的快递：深色底贴纸箱图，和品牌图一个调子
                ZStack {
                    Color(red: 0.10, green: 0.11, blue: 0.15)
                    Image("brand-unknown")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
    }
}

struct StatusTag: View {
    let status: PickupStatus
    var showRing: Bool = true

    private var tint: Color {
        switch status {
        case .pending: return PickupStyle.pending
        case .taken: return PickupStyle.text.opacity(0.45)
        case .expired: return PickupStyle.text.opacity(0.30)
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(tint)
                .frame(width: 5, height: 5)
            Text(status.label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PickupStyle.text.opacity(0.72))
            if showRing {
                Circle()
                    .strokeBorder(PickupStyle.text.opacity(0.22), lineWidth: 1)
                    .frame(width: 11, height: 11)
                    .padding(.leading, 1)
            }
        }
    }
}

/// 首页/统计页共用的小方块数字卡
/// 首页顶部的两张统计卡：走液态玻璃，跟着「减弱玻璃效果」一起退成实底。
struct StatTile: View {
    let icon: String
    let tint: Color
    let title: String
    let value: String

    @State private var settings = AppSettings.shared

    private let radius: CGFloat = 22

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .modifier(StatTileSurface(radius: radius, useGlass: !settings.reduceGlass))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 18, height: 18)
                    .background(tint.opacity(0.16), in: .rect(cornerRadius: 6))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PickupStyle.subtle)
            }
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(PickupStyle.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

private struct StatTileSurface: ViewModifier {
    var radius: CGFloat
    var useGlass: Bool

    func body(content: Content) -> some View {
        if useGlass {
            content.glassEffect(.regular, in: .rect(cornerRadius: radius, style: .continuous))
        } else {
            content
                .background(PickupStyle.cardFill, in: .rect(cornerRadius: radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
                )
        }
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(PickupStyle.text)
            .padding(.leading, 2)
    }
}

struct EmptyHint: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(PickupStyle.subtle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 18)
            .padding(.horizontal, 16)
            .background(PickupStyle.fieldFill, in: .rect(cornerRadius: 16))
    }
}
