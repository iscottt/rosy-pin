import SwiftUI
import UIKit

/// 首页：大标题 + 右上「+」按钮 + 两张统计卡，
/// 待取件用两列网格，下面是「所有取件码」标题和一串大行卡片，
/// 识别入口只剩右上角那颗「+」。
struct HomeView: View {
    @State private var store = PickupStore.shared
    @State private var settings = AppSettings.shared
    @State private var showAdd = false
    @State private var showAll = false
    @State private var selected: PickupItem?
    /// 左滑开了哪一条：同一时间只允许一行停在「删除」上
    @State private var openRow: String?
    /// 等确认删除的那条
    @State private var pendingDelete: PickupItem?
    /// 钉岛结果的一句话回执：前台时系统压着灵动岛，不吭声就像没反应
    @State private var toast: String?
    /// 调试参数：-openDetail 自动打开第一张待取件的详情，-openAdd 直接开识别面板
    @State private var didAutoOpen = false
    /// 简洁模式把标签栏藏了，得留个口子回设置
    @State private var showSettingsSheet = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    /// 首页列表只放最近的几条，剩下的去「所有取件码」里翻
    private var recentItems: [PickupItem] {
        Array(
            store.items
                .sorted { lhs, rhs in
                    if lhs.status != rhs.status { return lhs.status == .pending }
                    return lhs.createdAt > rhs.createdAt
                }
                .prefix(6)
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    statRow
                    if !store.pendingItems.isEmpty {
                        pendingSection
                    }
                    allCodesSection
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 120)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .background(AppBackdrop())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showAll) {
                AllCodesView()
            }
            .task {
                guard !didAutoOpen else { return }
                didAutoOpen = true
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-openAdd") {
                    // 启动瞬间就挂 sheet 有时会被首帧吞掉，等一拍再弹
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    showAdd = true
                }
                if args.contains("-openAll") { showAll = true }
                if args.contains("-openDetail") { selected = store.pendingItems.first }
                if args.contains("-openSwipe") { openRow = recentItems.first?.id }
            }
            .sheet(isPresented: $showSettingsSheet) {
                NavigationStack { SettingsView() }
            }
            .sheet(isPresented: $showAdd) {
                AddPickupView()
            }
            .sheet(item: $selected) { item in
                PickupDetailView(item: item)
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Label(toast, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: .capsule)
                        .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
                        .padding(.bottom, 96)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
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
    }

    /// 长按菜单里的「钉到灵动岛」：结果如实回一句，别让用户以为没反应
    private func pinToIsland(_ item: PickupItem) async {
        await store.promote(item)
        let text: String
        switch PickupActivity.shared.lastOutcome {
        case .started, .updated: text = "已钉上灵动岛，回桌面或锁屏就能看到"
        case .disabled: text = "实时活动被系统关掉了，去设置里打开"
        case .failed(let reason): text = "没能上岛：\(reason)"
        case .cleared, .idle: text = "没能起岛，再试一次"
        }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { toast = text }
        try? await Task.sleep(nanoseconds: 1_600_000_000)
        withAnimation(.easeOut(duration: 0.2)) { toast = nil }
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Text("取件码")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(PickupStyle.text)

            Spacer(minLength: 8)

            if settings.simpleMode {
                Button {
                    showSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(PickupStyle.text)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("打开设置")
            }

            Button {
                showAdd = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(PickupStyle.text)
                    .frame(width: 40, height: 40)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("添加取件码")
        }
    }

    // MARK: 统计卡

    private var statRow: some View {
        HStack(spacing: 12) {
            StatTile(
                icon: "clock.badge.exclamationmark.fill",
                tint: PickupStyle.warn,
                title: "待取",
                value: "\(store.pendingItems.count)"
            )
            StatTile(
                icon: "checkmark.seal.fill",
                tint: PickupStyle.pending,
                title: "本月已取",
                value: "\(store.takenThisMonth)"
            )
        }
    }

    // MARK: 待取件

    private var pendingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "待取件")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(store.pendingItems) { item in
                    Button {
                        selected = item
                    } label: {
                        PickupGridCard(item: item)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            Task { await pinToIsland(item) }
                        } label: {
                            Label("钉到灵动岛", systemImage: "bolt.horizontal.circle.fill")
                        }
                        Button {
                            UIPasteboard.general.string = item.code
                        } label: {
                            Label("复制取件码", systemImage: "doc.on.doc")
                        }
                        Button {
                            Task { await store.markTaken(item) }
                        } label: {
                            Label("标记已取", systemImage: "checkmark.circle")
                        }
                        Divider()
                        Button(role: .destructive) {
                            pendingDelete = item
                        } label: {
                            Label("删除取件码", systemImage: "trash")
                        }
                    } preview: {
                        PickupGridCard(item: item)
                            .frame(width: 210)
                    }
                }
            }
        }
    }

    // MARK: 所有取件码

    private var allCodesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                showAll = true
            } label: {
                HStack(spacing: 8) {
                    Text("所有取件码")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(PickupStyle.text)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PickupStyle.text.opacity(0.45))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if recentItems.isEmpty {
                EmptyHint(text: "这里还空着。按操作按钮识屏，或者点右下角手动识别。")
            } else {
                VStack(spacing: 12) {
                    ForEach(recentItems) { item in
                        SwipeDeleteContainer(
                            cornerRadius: 20,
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
                                PickupLargeRow(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 待取件网格卡

/// 一格里要塞下品牌、状态、码、驿站。码给足字号，
/// 站在驿站货架前扫一眼就要能读出来。
struct PickupGridCard: View {
    let item: PickupItem

    private var brand: BrandStyle { BrandStyle.of(carrier: item.carrier, station: item.station) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                BrandBadge(style: brand, size: 34)
                Spacer(minLength: 4)
                StatusTag(status: item.status)
            }

            Spacer(minLength: 10)

            Text(item.code)
                .font(.system(size: 23, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .kerning(0.3)
                .foregroundStyle(item.status == .pending ? PickupStyle.text : PickupStyle.text.opacity(0.45))
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Spacer(minLength: 6)

            // 品牌名靠左、驿站靠右，一行读完，别把格子撑高
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(item.carrierDisplay)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(PickupStyle.subtle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Text(item.stationDisplay)
                    .font(.system(size: 11))
                    .foregroundStyle(PickupStyle.subtle.opacity(0.8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .truncationMode(.tail)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background(PickupStyle.cardFill, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
        )
    }
}

// MARK: - 所有取件码大行卡

/// 列表里一行一条：左品牌图、中间大码、右驿站 + 状态。
struct PickupLargeRow: View {
    let item: PickupItem

    private var brand: BrandStyle { BrandStyle.of(carrier: item.carrier, station: item.station) }

    private var statusDate: String? {
        guard let takenAt = item.takenAt else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: takenAt)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            BrandBadge(style: brand, size: 54)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.code)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(item.status == .pending ? PickupStyle.text : PickupStyle.text.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(item.carrierDisplay)
                    .font(.system(size: 13))
                    .foregroundStyle(PickupStyle.subtle)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 5) {
                Text(item.stationDisplay)
                    .font(.system(size: 13))
                    .foregroundStyle(item.status == .pending ? PickupStyle.subtle : PickupStyle.subtle.opacity(0.7))
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: 5) {
                    if item.status == .taken {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(PickupStyle.pending)
                        if let statusDate {
                            Text(statusDate)
                                .font(.system(size: 12))
                                .foregroundStyle(PickupStyle.pending)
                        }
                    } else {
                        Circle()
                            .fill(PickupStyle.pending)
                            .frame(width: 6, height: 6)
                        Text("待取")
                            .font(.system(size: 12))
                            .foregroundStyle(PickupStyle.subtle)
                    }
                }
            }
            .frame(maxWidth: 150, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PickupStyle.cardFill, in: .rect(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
        )
    }
}

#Preview {
    HomeView()
        .preferredColorScheme(.dark)
}
