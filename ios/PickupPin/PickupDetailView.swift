import SwiftUI

/// 取件详情。参考 App 的详情页是「大码 + 元信息 + 一排动作」，
/// 这里额外保留「钉到灵动岛」这个本项目的核心能力。
struct PickupDetailView: View {
    let item: PickupItem

    @State private var store = PickupStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    @State private var settings = AppSettings.shared
    /// 钉岛结果：系统在 App 前台时会先压住灵动岛，不给一句话用户会以为没反应
    @State private var pinToast: String?
    @State private var pinError: String?
    @State private var confirmDelete = false

    private var brand: BrandStyle { BrandStyle.of(carrier: item.carrier, station: item.station) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    codeCard
                    metaCard
                    actions
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 30)
            }
            .background(AppBackdrop())
            .navigationTitle(brand.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.fraction(0.92), .large])
        .presentationDragIndicator(.visible)
        .overlay(alignment: .bottom) {
            if let pinToast {
                Label(pinToast, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: .capsule)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
                    .padding(.bottom, 46)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .alert("没能上岛", isPresented: Binding(get: { pinError != nil }, set: { if !$0 { pinError = nil } })) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(pinError ?? "")
        }
    }

    private var codeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                BrandBadge(style: brand, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.stationDisplay)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(PickupStyle.text)
                        .lineLimit(1)
                    Text(item.kind.label)
                        .font(.system(size: 11))
                        .foregroundStyle(PickupStyle.subtle)
                }
                Spacer(minLength: 6)
                StatusTag(status: item.status)
            }

            DashedRule()

            Text(item.code)
                .font(.system(size: 42, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .kerning(0.5)
                .foregroundStyle(PickupStyle.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(CardMaterial())
    }

    private var metaCard: some View {
        VStack(spacing: 0) {
            metaRow("归属", item.owner)
            divider
            metaRow("识别置信度", "\(Int(item.confidence * 100))%")
            divider
            metaRow("添加时间", item.createdAt.formatted(date: .abbreviated, time: .shortened))
            if let cabinet = item.cabinet, !cabinet.isEmpty {
                divider
                metaRow("柜号", cabinet)
            }
            if let takenAt = item.takenAt {
                divider
                metaRow("取件时间", takenAt.formatted(date: .abbreviated, time: .shortened))
            }
        }
        .background(PickupStyle.text.opacity(0.04), in: .rect(cornerRadius: 18))
    }

    private func metaRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(PickupStyle.subtle)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PickupStyle.text)
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
    }

    private var divider: some View {
        Rectangle()
            .fill(PickupStyle.text.opacity(0.06))
            .frame(height: 0.5)
            .padding(.leading, 16)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    guard item.status == .pending else {
                        pinError = "这条已经取过了，岛上只钉待取的码。先点「恢复待取」再钉。"
                        return
                    }
                    await store.promote(item)
                    switch PickupActivity.shared.lastOutcome {
                    case .started, .updated:
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            pinToast = "已钉上灵动岛，回桌面或锁屏就能看到"
                        }
                        try? await Task.sleep(nanoseconds: 1_800_000_000)
                        dismiss()
                    case .disabled:
                        pinError = "系统设置里关掉了取件噜的「实时活动」。到 设置 › 取件噜 › 实时活动 打开后再点一次。"
                    case .failed(let reason):
                        pinError = "码已经存好了，但没能上岛：\(reason)"
                    case .cleared, .idle:
                        pinError = "没能起岛，请再点一次。"
                    }
                }
            } label: {
                Label("钉到灵动岛", systemImage: "bolt.horizontal.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .primaryAction()

            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = item.code
                    copied = true
                } label: {
                    Label(copied ? "已复制" : "复制取件码", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 14, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .foregroundStyle(PickupStyle.text)
                .glassEffect(.regular.interactive(), in: .capsule)

                Button {
                    Task {
                        if item.status == .pending {
                            await store.markTaken(item)
                        } else {
                            await store.markPending(item)
                        }
                        dismiss()
                    }
                } label: {
                    Label(item.status == .pending ? "标记已取" : "恢复待取",
                          systemImage: item.status == .pending ? "checkmark.circle" : "arrow.uturn.backward")
                        .font(.system(size: 14, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .foregroundStyle(PickupStyle.text)
                .glassEffect(.regular.interactive(), in: .capsule)
            }

            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Text("删除这条")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color(red: 1, green: 0.42, blue: 0.42))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)
            .confirmationDialog(
                "删除这条取件码？",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    Task {
                        await store.remove(item)
                        dismiss()
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("\(item.code) · \(item.stationDisplay)，删了找不回来。")
            }
        }
    }
}
