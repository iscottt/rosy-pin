import SwiftUI

/// 所有取件码：按状态筛选，列表式排列。
struct AllCodesView: View {
    @State private var store = PickupStore.shared
    @State private var filter: PickupStatus?
    @State private var selected: PickupItem?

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
                            Button {
                                selected = item
                            } label: {
                                AllCodesRow(item: item)
                            }
                            .buttonStyle(.plain)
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
