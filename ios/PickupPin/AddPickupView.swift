import SwiftUI

/// 添加取件码：上半部分粘贴/输入任意文本交给 Rust 识别，
/// 下半部分是手动录入（识别不准时的兜底）。
struct AddPickupView: View {
    @State private var store = PickupStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var manualCode = ""
    @State private var manualStation = ""
    @State private var manualCarrier = ""
    @State private var note: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    recognizeCard
                    manualCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .background(AppBackdrop())
            .navigationTitle("添加取件码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
    }

    // MARK: 识别

    private var recognizeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("粘贴短信或其他文字")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PickupStyle.subtle)

            TextEditor(text: $text)
                .scrollContentBackground(.hidden)
                .font(.system(size: 13))
                .foregroundStyle(PickupStyle.text)
                .frame(height: 110)
                .padding(10)
                .background(PickupStyle.text.opacity(0.05), in: .rect(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("例如：您的快递已到菜鸟驿站，取件码 27-2-0143")
                            .font(.system(size: 13))
                            .foregroundStyle(PickupStyle.text.opacity(0.25))
                            .padding(.horizontal, 15)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }

            HStack(spacing: 10) {
                Button {
                    text = UIPasteboard.general.string ?? ""
                } label: {
                    Label("从剪贴板粘贴", systemImage: "doc.on.clipboard")
                        .font(.system(size: 13, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .foregroundStyle(PickupStyle.text)
                .glassEffect(.regular.interactive(), in: .capsule)

                Button {
                    Task {
                        let found = await store.ingest(ocrText: text)
                        if found.isEmpty {
                            note = "没认出取件码，试试手动录入"
                        } else {
                            dismiss()
                        }
                    }
                } label: {
                    Label("识别并添加", systemImage: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .primaryAction()
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
            }

            if let note {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(red: 1, green: 0.62, blue: 0.42))
            }
        }
        .modifier(CardMaterial())
    }

    // MARK: 手动

    private var manualCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("手动录入")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PickupStyle.subtle)

            field("取件码", text: $manualCode, placeholder: "27-2-0143")
            field("驿站 / 地点", text: $manualStation, placeholder: "杭州西湖区文三路 118 号店")
            field("快递公司", text: $manualCarrier, placeholder: "菜鸟驿站")

            Button {
                let item = PickupItem(
                    code: manualCode.trimmingCharacters(in: .whitespaces),
                    station: manualStation.isEmpty ? nil : manualStation,
                    carrier: manualCarrier.isEmpty ? nil : manualCarrier,
                    confidence: 1,
                )
                Task {
                    await store.add(item)
                    dismiss()
                }
            } label: {
                Text("保存")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .primaryAction()
            .disabled(manualCode.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(manualCode.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
        }
        .modifier(CardMaterial())
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(PickupStyle.subtle)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(size: 14))
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(PickupStyle.text.opacity(0.05), in: .rect(cornerRadius: 10))
        }
    }
}
