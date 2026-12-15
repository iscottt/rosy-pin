import SwiftUI

/// 设置页：分组卡片 + 彩色图标行，参照参考 App 的节奏。
/// 顺序是「识别入口 → 外观与灵动岛 → 帮助 → 数据 → 关于」。
/// 标题不再交给导航栏，自己做 34pt 大标题，位置和首页第一行对齐。
struct SettingsView: View {
    @State private var store = PickupStore.shared
    @State private var settings = AppSettings.shared
    @State private var showClearConfirm = false
    @State private var showReminderHint = false
    @State private var showFeedbackHint = false

    /// 调试参数 -pushShortcut / -pushAll / -pushAppearance 直接压到下钻页，方便截图
    @State private var path: [Destination] = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-pushShortcut") { return [.shortcut] }
        if args.contains("-pushAll") { return [.allCodes] }
        if args.contains("-pushAppearance") { return [.appearance] }
        #endif
        return []
    }()

    enum Destination: Hashable {
        case shortcut, allCodes, appearance, liveActivity, help
    }

    private let cardRadius: CGFloat = 20

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    group {
                        navRow(icon: "wand.and.rays", tint: Color(red: 0.92, green: 0.40, blue: 0.60),
                               title: "快捷指令识别", destination: .shortcut)
                        divider
                        buttonRow(icon: "bell.fill", tint: PickupStyle.blue, title: "取件提醒") {
                            showReminderHint = true
                        }
                    }

                    group {
                        navRow(icon: "circle.lefthalf.filled", tint: Color(red: 0.70, green: 0.34, blue: 0.95),
                               title: "外观与显示", destination: .appearance)
                        divider
                        navRow(icon: "iphone.gen3", tint: Color(red: 0.16, green: 0.52, blue: 0.96),
                               title: "实时活动（灵动岛）", destination: .liveActivity)
                        divider
                        navRow(icon: "tray.full.fill", tint: Color(red: 0.36, green: 0.33, blue: 0.86),
                               title: "所有取件码", destination: .allCodes)
                    }

                    group {
                        ShareLink(item: "取件噜 —— 用操作按钮识屏，把取件码钉到灵动岛。") {
                            rowLabel(icon: "person.2.badge.plus.fill",
                                     tint: Color(red: 0.42, green: 0.28, blue: 0.95),
                                     title: "推荐给朋友")
                        }
                        .buttonStyle(.plain)
                        divider
                        navRow(icon: "questionmark.circle.fill", tint: Color(red: 0.20, green: 0.58, blue: 0.98),
                               title: "常见问题", destination: .help)
                        divider
                        buttonRow(icon: "envelope.fill", tint: Color(red: 0.36, green: 0.42, blue: 0.98),
                                  title: "用户反馈") {
                            showFeedbackHint = true
                        }
                    }

                    group {
                        buttonRow(icon: "trash.fill", tint: Color(red: 1, green: 0.36, blue: 0.36),
                                  title: "清空所有取件码", destructive: true) {
                            showClearConfirm = true
                        }
                    }

                    group {
                        infoRow("版本", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                        divider
                        infoRow("识别内核", "Rust \(PickupOCR.coreVersion)")
                        divider
                        infoRow("数据", "全部存在本机")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 120)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .background(AppBackdrop())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .shortcut: ShortcutSetupView()
                case .allCodes: AllCodesView()
                case .appearance: AppearanceSettingsView()
                case .liveActivity: LiveActivitySettingsView()
                case .help: HelpView()
                }
            }
            .confirmationDialog("清空所有取件码？", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("清空", role: .destructive) {
                    Task { await store.clear() }
                }
                Button("取消", role: .cancel) {}
            }
            .alert("取件提醒", isPresented: $showReminderHint) {
                Button("好", role: .cancel) {}
            } message: {
                Text("本地版还没接通知调度。想先要一个「临期提醒」，说一声我加。")
            }
            .alert("用户反馈", isPresented: $showFeedbackHint) {
                Button("好", role: .cancel) {}
            } message: {
                Text("把截图和机型发到 hi@pickuppin.app，或者在工程里提 issue。")
            }
        }
    }

    // MARK: 头部

    /// 和首页同一套：34pt 粗体、左边贴齐，不再走导航栏的大标题
    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Text("设置")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(PickupStyle.text)
            Spacer(minLength: 8)
        }
    }

    // MARK: 卡片与行

    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(PickupStyle.cardFill, in: .rect(cornerRadius: cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                    .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
            )
    }

    private var divider: some View {
        Rectangle()
            .fill(PickupStyle.hairline)
            .frame(height: 0.5)
            .padding(.leading, 58)
    }

    private func rowLabel(icon: String, tint: Color, title: String,
                          destructive: Bool = false, showsChevron: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: .rect(cornerRadius: 8))
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(destructive ? Color(red: 1, green: 0.36, blue: 0.36) : PickupStyle.text)
            Spacer(minLength: 8)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PickupStyle.subtle.opacity(0.5))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .contentShape(.rect)
    }

    private func navRow(icon: String, tint: Color, title: String, destination: Destination) -> some View {
        NavigationLink(value: destination) {
            rowLabel(icon: icon, tint: tint, title: title, showsChevron: true)
        }
        .buttonStyle(.plain)
    }

    private func buttonRow(icon: String, tint: Color, title: String,
                           destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(icon: icon, tint: tint, title: title, destructive: destructive, showsChevron: true)
        }
        .buttonStyle(.plain)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(PickupStyle.text)
            Spacer()
            Text(value)
                .font(.system(size: 15))
                .foregroundStyle(PickupStyle.subtle)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }
}

#Preview {
    SettingsView()
        .preferredColorScheme(.dark)
}
