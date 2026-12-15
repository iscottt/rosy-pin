import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// 深浅色自适应：给同一个语义色两套值，系统切外观时自动换。
func pickupAdaptive(_ light: (Double, Double, Double, Double),
                    _ dark: (Double, Double, Double, Double)) -> Color {
    #if canImport(UIKit)
    return Color(UIColor { trait in
        let v = trait.userInterfaceStyle == .light ? light : dark
        return UIColor(red: v.0, green: v.1, blue: v.2, alpha: v.3)
    })
    #else
    return Color(red: dark.0, green: dark.1, blue: dark.2).opacity(dark.3)
    #endif
}

/// 全局视觉令牌。液态玻璃负责「材质」，这里只负责「颜色与节奏」——
/// 玻璃本身不要叠太多自绘阴影，否则在浅色壁纸上会脏。
enum PickupStyle {
    static let ink = Color(red: 0.043, green: 0.051, blue: 0.071)
    static let inkElevated = Color(red: 0.086, green: 0.098, blue: 0.129)
    static let paper = Color.white
    /// 正文：深色白、浅色近黑
    static let text = pickupAdaptive((0.07, 0.08, 0.11, 1), (1, 1, 1, 1))
    /// 反色：垫在 text 色块上的字
    static let canvas = pickupAdaptive((1, 1, 1, 1), (0.03, 0.05, 0.09, 1))
    static let subtle = pickupAdaptive((0.07, 0.08, 0.11, 0.55), (1, 1, 1, 0.60))
    static let hairline = pickupAdaptive((0.07, 0.08, 0.11, 0.14), (1, 1, 1, 0.16))
    /// 深色卡片底：#1B1D26
    static let cardFill = pickupAdaptive((1, 1, 1, 0.90), (27 / 255, 29 / 255, 38 / 255, 1))
    static let cardStroke = pickupAdaptive((0.07, 0.08, 0.11, 0.08), (1, 1, 1, 0.06))
    /// 输入框、信息条这类「比卡片再低一层」的填充
    static let fieldFill = pickupAdaptive((0.07, 0.08, 0.11, 0.05), (1, 1, 1, 0.05))
    /// 纸箱胶带的那点暖黄，只用在强调元素上
    static let tape = Color(red: 0.98, green: 0.74, blue: 0.31)
    /// 「钉到灵动岛」这颗蓝色液态玻璃按钮
    static let pinBlue = Color(red: 0.20, green: 0.50, blue: 0.98)

    static let cardGradient = LinearGradient(
        colors: [
            Color(red: 0.055, green: 0.063, blue: 0.086),
            Color(red: 0.098, green: 0.110, blue: 0.145)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let pageGradient = LinearGradient(
        colors: [
            Color(red: 0.07, green: 0.09, blue: 0.16),
            Color(red: 0.11, green: 0.10, blue: 0.18),
            Color(red: 0.05, green: 0.06, blue: 0.10)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - 纸箱占位图

/// 有资源就贴真图，没打进资源就退回 SF Symbol，保证任何构建都能出画面。
struct ParcelBoxArt: View {
    var size: CGFloat

    var body: some View {
        #if PICKUP_RENDER
        // 只有命令行出图工具走这条分支：它没有 App bundle，取不到 Asset Catalog
        Image(nsImage: PreviewAssets.parcelBox)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
        #else
        Image("ParcelBox")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
        #endif
    }
}

// MARK: - 虚线分隔

struct DashedRule: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: proxy.size.width, y: 0.5))
            }
            .stroke(PickupStyle.hairline, style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
        }
        .frame(height: 1)
    }
}

// MARK: - 玻璃胶囊

/// 小组件进程里不做 glassEffect：Live Activity 是静态快照渲染，
/// 真玻璃材质在那里会退化成一块灰饼。这里用等效的半透明胶囊兜住。
struct GlassPill: ViewModifier {
    var tint: Color = .white
    /// 灵动岛展开态那种窄栏位用：内边距收紧，保证文字永远是横着一行
    var dense: Bool = false

    func body(content: Content) -> some View {
        #if PICKUP_WIDGET
        content
            .padding(.horizontal, dense ? 9 : 12)
            .padding(.vertical, dense ? 4 : 6)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.16))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(tint.opacity(0.18), lineWidth: 0.5)
                    )
            )
        #else
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .glassEffect(.regular.interactive(), in: .capsule)
        #endif
    }
}

extension View {
    func glassPill(tint: Color = .white, dense: Bool = false) -> some View {
        modifier(GlassPill(tint: tint, dense: dense))
    }

    /// 主操作按钮（钉到灵动岛 / 识别并添加 / 保存）：蓝色液态玻璃胶囊
    func primaryAction() -> some View {
        self
            .foregroundStyle(.white)
            .glassEffect(.regular.tint(PickupStyle.pinBlue).interactive(), in: .capsule)
    }

    /// App 内的玻璃卡片：iOS 27 的液态玻璃就是一块连续材质，
    /// 内容自己在上面浮着，不要再加投影和描边来抢戏。
    func glassCard(cornerRadius: CGFloat = 28) -> some View {
        self
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }

    /// 设置里开了「减弱玻璃效果」时，卡片退成实底
    func plainCard(cornerRadius: CGFloat = 28) -> some View {
        self
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PickupStyle.cardFill, in: .rect(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
            )
    }
}
