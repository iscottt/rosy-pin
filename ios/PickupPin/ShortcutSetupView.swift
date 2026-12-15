import SwiftUI

/// 快捷指令识别引导页。结构照参考 App：居中图标 + 一句话说明 + 主按钮 + 步骤卡。
struct ShortcutSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showVideoHint = false

    private let steps: [(String, String)] = [
        ("安装快捷指令", "点上方按钮安装「钉住取件码」快捷指令"),
        ("创建自动化", "打开「快捷指令」→ 自动化 → 收到信息时 → 立即运行"),
        ("第一次运行会弹权限", "允许读取剪贴板与通知即可，之后全自动"),
        ("长按操作按钮也能用", "设置 → 操作按钮 → 快捷指令 → 选这条")
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                shortcutIcon
                    .padding(.top, 28)

                Text("自动识别取件短信")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(PickupStyle.text)
                    .padding(.top, 18)

                Text("通过快捷指令自动化，实现收到短信时自动识别\n并提取取件码信息")
                    .font(.system(size: 12.5))
                    .foregroundStyle(PickupStyle.subtle)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)

                primaryButton
                    .padding(.top, 26)

                secondaryButton
                    .padding(.top, 10)

                Text("需要先安装取件码快捷指令")
                    .font(.system(size: 11))
                    .foregroundStyle(PickupStyle.text.opacity(0.32))
                    .padding(.top, 12)

                stepsCard
                    .padding(.top, 26)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 40)
        }
        .background(AppBackdrop())
        .navigationTitle("快捷指令识别")
        .navigationBarTitleDisplayMode(.inline)
        .alert("视频教程", isPresented: $showVideoHint) {
            Button("好", role: .cancel) {}
        } message: {
            Text("本地演示版没有内置视频，按下面的步骤手动配一遍即可。")
        }
    }

    private var shortcutIcon: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.92, green: 0.36, blue: 0.62),
                        Color(red: 0.42, green: 0.38, blue: 0.95),
                        Color(red: 0.32, green: 0.62, blue: 0.98)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 96, height: 96)
            .overlay(
                Image(systemName: "wand.and.rays")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(PickupStyle.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(PickupStyle.text.opacity(0.22), lineWidth: 0.5)
            )
            .shadow(color: Color(red: 0.45, green: 0.35, blue: 0.9).opacity(0.45), radius: 24, y: 10)
    }

    private var primaryButton: some View {
        Button {
            if let url = URL(string: "shortcuts://") {
                openURL(url)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                Text("安装快捷指令")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(PickupStyle.canvas)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.98, green: 0.42, blue: 0.42), Color(red: 0.94, green: 0.28, blue: 0.30)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: .capsule
            )
        }
        .buttonStyle(.plain)
    }

    private var secondaryButton: some View {
        Button {
            showVideoHint = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text("查看配置视频教程")
                    .font(.system(size: 14, weight: .medium))
            }
            .foregroundStyle(PickupStyle.text.opacity(0.9))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(PickupStyle.text.opacity(0.08), in: .capsule)
        }
        .buttonStyle(.plain)
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("设置步骤")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PickupStyle.subtle)

            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(PickupStyle.text)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(PickupStyle.text.opacity(0.12)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(step.0)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(PickupStyle.text)
                        Text(step.1)
                            .font(.system(size: 12))
                            .foregroundStyle(PickupStyle.subtle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PickupStyle.cardFill, in: .rect(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
        )
    }
}

#Preview {
    NavigationStack { ShortcutSetupView() }
        .preferredColorScheme(.dark)
}
