import SwiftUI

/// 灵动岛展开态的版式：左边品牌图标，右边标题 + 驿站名 + 「全部取件码」，
/// 虚线下面把码拉满 —— 和锁屏横幅同一张卡（`PickupCardView`），只把内边距收紧。
///
/// 整块塞在 `DynamicIslandExpandedRegion(.bottom)` 里：摄像头那一条归系统，
/// 内容从摄像头下方开始排，就不会被传感器挖空压到。
struct IslandExpandedLayout: View {
    var card: PickupCardModel
    /// App 里 `-previewIsland` 用的预览：先留一条空白模拟摄像头的挖空高度，
    /// 让预览的起始位置和真岛对得上。
    var simulateCameraRow: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            if simulateCameraRow {
                Color.clear.frame(height: 24)
            }
            PickupCardView(model: card, boxSize: 50)
                .padding(.horizontal, 10)
                .padding(.bottom, 2)
        }
    }
}
