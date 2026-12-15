import Charts
import SwiftUI

/// 统计页：四格数字 + 月度趋势。数字全部由本地取件记录算出。
struct StatsView: View {
    @State private var store = PickupStore.shared

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    LazyVGrid(columns: columns, spacing: 12) {
                        StatTile(icon: "calendar", tint: PickupStyle.blue, title: "本月取件",
                                 value: "\(store.takenThisMonth)")
                        StatTile(icon: "shippingbox.fill", tint: PickupStyle.pending, title: "累计取件",
                                 value: "\(store.takenTotal)")
                        StatTile(icon: "chart.line.uptrend.xyaxis", tint: PickupStyle.warn, title: "周均取件",
                                 value: String(format: "%.1f", store.weeklyAverage))
                        StatTile(icon: "sparkles", tint: Color(red: 0.88, green: 0.36, blue: 0.85), title: "最常用",
                                 value: store.favoriteBrand)
                    }

                    trendCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 4)
                .padding(.bottom, 120)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .background(AppBackdrop())
            .navigationTitle("统计")
        }
    }

    private var trendCard: some View {
        let series = store.monthlyCounts(months: 6)
        let maxCount = max(series.map(\.count).max() ?? 0, 1)

        return VStack(alignment: .leading, spacing: 14) {
            Text("月度趋势")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PickupStyle.text)

            Chart {
                ForEach(series, id: \.month) { point in
                    AreaMark(
                        x: .value("月份", point.month, unit: .month),
                        y: .value("件数", point.count)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [PickupStyle.blue.opacity(0.42), PickupStyle.blue.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("月份", point.month, unit: .month),
                        y: .value("件数", point.count)
                    )
                    .foregroundStyle(PickupStyle.blue)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("月份", point.month, unit: .month),
                        y: .value("件数", point.count)
                    )
                    .foregroundStyle(PickupStyle.blue)
                    .symbolSize(38)
                }
            }
            // 留一点顶部余量，线不会贴着边框
            .chartYScale(domain: 0...(Double(maxCount) * 1.25))
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.defaultDigits), centered: true)
                        .foregroundStyle(PickupStyle.subtle)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(PickupStyle.text.opacity(0.06))
                    AxisValueLabel().foregroundStyle(PickupStyle.text.opacity(0.35))
                }
            }
            .frame(height: 176)
        }
        .padding(16)
        .background(PickupStyle.cardFill, in: .rect(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
        )
    }
}

#Preview {
    StatsView()
        .preferredColorScheme(.dark)
}
