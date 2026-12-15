import SwiftUI
import ActivityKit

/// 实时活动设置：看岛上现在挂着哪条，重钉一手或者收走。
struct LiveActivitySettingsView: View {
    @State private var store = PickupStore.shared
    @State private var pinned: PickupItem?

    private var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    var body: some View {
        List {
            Section {
                if let pinned {
                    HStack(spacing: 14) {
                        Image(systemName: "bolt.horizontal.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(PickupStyle.tape)
                            .frame(width: 34, height: 34)
                            .background(PickupStyle.tape.opacity(0.16), in: .rect(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(pinned.code)
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(PickupStyle.text)
                            Text(pinned.stationDisplay)
                                .font(.system(size: 12))
                                .foregroundStyle(PickupStyle.subtle)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 2)
                } else {
                    Text("还没有待取的取件码，岛上是空的。")
                        .font(.system(size: 14))
                        .foregroundStyle(PickupStyle.subtle)
                }
            } footer: {
                Text(isEnabled ? "系统允许本 App 使用实时活动。" : "系统里关了这个 App 的实时活动，去设置里打开才能上岛。")
            }
            .listRowBackground(PickupStyle.cardFill)

            Section {
                Button {
                    Task { await repin() }
                } label: {
                    Label("重新钉到灵动岛", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(store.pendingItems.isEmpty)

                Button(role: .destructive) {
                    Task {
                        await PickupActivity.shared.stop()
                        pinned = nil
                    }
                } label: {
                    Label("结束灵动岛", systemImage: "xmark.circle")
                }
            }
            .listRowBackground(PickupStyle.cardFill)
        }
        .scrollContentBackground(.hidden)
        .background(AppBackdrop())
        .navigationTitle("实时活动（灵动岛）")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { pinned = store.pendingItems.first }
    }

    private func repin() async {
        await PickupActivity.shared.sync(store.pendingItems)
        pinned = store.pendingItems.first
    }
}

/// 常见问题：只留真会被问到的几条
struct HelpView: View {
    private let items: [(String, String)] = [
        ("怎么用操作按钮识字？",
         "设置 → 操作按钮 → 快捷指令 → 选「钉住取件码」。之后在驿站短信或取件页长按操作按钮，屏幕闪一下，取件码就上岛了。"),
        ("不改操作按钮能用吗？",
         "能。打开 App 会自动读一次剪贴板，复制了取件短信再进来就行；也可以点首页的「识别取件码」手动粘贴。"),
        ("取件码会上传吗？",
         "不会。解析在 Rust 内核里跑，数据只写本机 UserDefaults，不联网。"),
        ("岛上的码什么时候消失？",
         "8 小时后由系统自动收走，也可以在「实时活动（灵动岛）」里手动结束。")
    ]

    var body: some View {
        List {
            Section {
                ForEach(items, id: \.0) { question, answer in
                    DisclosureGroup {
                        Text(answer)
                            .font(.system(size: 13))
                            .foregroundStyle(PickupStyle.subtle)
                            .padding(.vertical, 4)
                    } label: {
                        Text(question)
                            .font(.system(size: 15))
                            .foregroundStyle(PickupStyle.text)
                    }
                }
            }
            .listRowBackground(PickupStyle.cardFill)
        }
        .scrollContentBackground(.hidden)
        .background(AppBackdrop())
        .navigationTitle("常见问题")
        .navigationBarTitleDisplayMode(.inline)
    }
}
