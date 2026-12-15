import AppKit
import SwiftUI

// 命令行出图工具：把仓库里真实的 PickupCardView 渲染成 PNG。
// 仅用于文档预览，不是真机截图。

enum PreviewAssets {
    static let parcelBox: NSImage = {
        let path = ProcessInfo.processInfo.environment["PARCEL_BOX"] ?? "preview/parcel-box.png"
        guard let image = NSImage(contentsOfFile: path) else {
            fatalError("缺少纸箱图：\(path)")
        }
        return image
    }()
}

let sample = PickupCardModel(
    primaryCode: "27-2-0143",
    station: "杭州西湖区文三路 118 号店",
    carrier: "菜鸟驿站",
    totalCount: 3
)

/// 锁屏横幅：与 PickupLiveActivityWidget 里的 LockScreenCard 完全一致
func lockScreenCard() -> some View {
    PickupCardView(model: sample)
        .padding(16)
        .background(PickupStyle.cardGradient, in: .rect(cornerRadius: 28))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(.white.opacity(0.09), lineWidth: 0.5)
        )
}

/// 展开态灵动岛：按 widget 里各 region 的相对位置复刻
func expandedIsland() -> some View {
    VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .top, spacing: 12) {
            ParcelBoxArt(size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text("快递取件码")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text(sample.station)
                    .font(.system(size: 11))
                    .foregroundStyle(PickupStyle.subtle)
                    .lineLimit(1)
            }
            .padding(.top, 4)
            Spacer(minLength: 4)
            AllCodesPill(count: sample.totalCount, compact: true)
        }

        VStack(alignment: .leading, spacing: 6) {
            DashedRule()
            Text(sample.primaryCode)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .kerning(0.5)
                .foregroundStyle(.white)
        }
        .padding(.leading, 58)
        .padding(.top, 8)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 14)
    .frame(width: 371, alignment: .leading)
    .background(.black, in: .rect(cornerRadius: 44))
}

func wallpaper() -> some View {
    ZStack {
        PickupStyle.pageGradient
        Circle()
            .fill(Color(red: 0.36, green: 0.46, blue: 0.95).opacity(0.55))
            .frame(width: 340, height: 340)
            .offset(x: -120, y: -180)
            .blur(radius: 80)
        Circle()
            .fill(PickupStyle.tape.opacity(0.30))
            .frame(width: 280, height: 280)
            .offset(x: 150, y: 160)
            .blur(radius: 90)
    }
}

@MainActor
func writePNG<V: View>(_ view: V, size: CGSize, to path: String) throws {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    renderer.scale = 3
    guard let cgImage = renderer.cgImage else {
        throw NSError(domain: "render", code: 1, userInfo: [NSLocalizedDescriptionKey: "渲染失败 \(path)"])
    }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "render", code: 2, userInfo: [NSLocalizedDescriptionKey: "编码失败 \(path)"])
    }
    try data.write(to: URL(fileURLWithPath: path))
    print("已写出 \(path)")
}

@MainActor
func run() throws {
    try writePNG(
        ZStack {
            wallpaper()
            lockScreenCard().padding(.horizontal, 12).padding(.vertical, 18)
        },
        size: CGSize(width: 393, height: 210),
        to: "preview/card-lock-screen.png"
    )
    try writePNG(
        ZStack {
            wallpaper()
            expandedIsland()
        },
        size: CGSize(width: 393, height: 200),
        to: "preview/card-island-expanded.png"
    )
}

try MainActor.assumeIsolated { try run() }
