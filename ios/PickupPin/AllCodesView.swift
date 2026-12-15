import SwiftUI

/// 所有取件码：按状态筛选，列表式排列。
struct AllCodesView: View {
    @State private var store = PickupStore.shared
    @State private var filter: PickupStatus?
    @State private var selected: PickupItem?
    /// 左滑开了哪一行，同一时间只允许一行
    @State private var openRow: String?
    /// 等确认删除的那条
    @State private var pendingDelete: PickupItem?

    private var visible: [PickupItem] {
        guard let filter else { return store.items }
        return store.items.filter { $0.status == filter }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                filterRow

                if visible.isEmpty {
                    EmptyHint(text: "这个分类下还没有记录")
                } else {
                    VStack(spacing: 10) {
                        ForEach(visible) { item in
                            SwipeDeleteContainer(
                                cornerRadius: 16,
                                isOpen: openRow == item.id,
                                onOpenChanged: { open in
                                    openRow = open ? item.id : (openRow == item.id ? nil : openRow)
                                },
                                onDelete: {
                                    openRow = nil
                                    pendingDelete = item
                                }
                            ) {
                                Button {
                                    guard openRow == nil else { return }
                                    selected = item
                                } label: {
                                    AllCodesRow(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 120)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(AppBackdrop())
        .navigationTitle("所有取件码")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selected) { item in
            PickupDetailView(item: item)
        }
        .task {
            if ProcessInfo.processInfo.arguments.contains("-openSwipe") {
                openRow = visible.first?.id
            }
        }
        .alert(
            "删除这条取件码？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { item in
            Button("删除", role: .destructive) {
                Task { await store.remove(item) }
            }
            Button("取消", role: .cancel) {}
        } message: { item in
            Text("\(item.code) · \(item.stationDisplay)\n删掉之后灵动岛会换下一条待取的码。")
        }
    }

    private var filterRow: some View {
        HStack(spacing: 8) {
            chip(title: "全部", value: nil)
            chip(title: "待取", value: .pending)
            chip(title: "已取", value: .taken)
            chip(title: "已过期", value: .expired)
            Spacer(minLength: 0)
        }
    }

    private func chip(title: String, value: PickupStatus?) -> some View {
        let active = filter == value
        return Button {
            filter = value
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(active ? PickupStyle.canvas : PickupStyle.text.opacity(0.75))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(active ? PickupStyle.text : PickupStyle.text.opacity(0.08), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

struct AllCodesRow: View {
    let item: PickupItem

    private var brand: BrandStyle { BrandStyle.of(carrier: item.carrier, station: item.station) }

    var body: some View {
        HStack(spacing: 12) {
            BrandBadge(style: brand, size: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.code)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(item.status == .pending ? PickupStyle.text : PickupStyle.text.opacity(0.55))
                Text(item.stationDisplay)
                    .font(.system(size: 11))
                    .foregroundStyle(PickupStyle.subtle)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            StatusTag(status: item.status)
        }
        .padding(.horizontal, 14)
        .frame(height: 66)
        .background(PickupStyle.cardFill, in: .rect(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
        )
    }
}

#Preview {
    NavigationStack { AllCodesView() }
        .preferredColorScheme(.dark)
}
