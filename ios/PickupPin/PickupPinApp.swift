import SwiftUI

@main
struct PickupPinApp: App {
    init() {
        // 灵动岛上的「标记已取件」跑在 App 进程里，这里接住它的通知。
        // 进程可能是被这次点击从后台拉起来的，所以观察者放在 App 初始化里注册。
        NotificationCenter.default.addObserver(
            forName: .pickupMarkTakenRequested,
            object: nil,
            queue: .main
        ) { note in
            guard let code = note.object as? String else { return }
            Task { @MainActor in
                let store = PickupStore.shared
                let target = store.items.first { $0.code == code && $0.status == .pending }
                    ?? store.pendingItems.first
                if let target {
                    await store.markTaken(target)
                }
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-previewIsland") {
                IslandPreviewScreen()
            } else {
                root
            }
            #else
            root
            #endif
        }
    }

    /// 操作按钮链路是「快捷指令 → AppIntent」，这里保留 URL 兜底：
    /// 有些用户更喜欢用「打开 URL」把文本塞进来，或者从灵动岛点回来。
    private var root: some View {
        RootView()
            .onOpenURL { url in
                handle(url)
            }
    }

    private func handle(_ url: URL) {
        guard url.scheme == "pickuppin" else { return }
        switch url.host {
        case "pin":
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            guard let text = components?.queryItems?.first(where: { $0.name == "text" })?.value,
                  !text.isEmpty else { return }
            Task { await PickupStore.shared.ingest(ocrText: text) }
        case "clear":
            Task { await PickupStore.shared.clear() }
        default:
            // pickuppin://all 只需要把 App 拉到前台，列表本来就在首屏
            break
        }
    }
}

#if DEBUG
/// `-previewIsland`：拿真岛同一份 `IslandExpandedContent` 画一张等宽预览。
/// 模拟器里长按灵动岛要看运气，改版式时截这张更省事。
struct IslandPreviewScreen: View {
    /// `-previewUnknown` 换成一条认不出品牌的待取件，专门看纸箱兜底图。
    private var card: PickupCardModel {
        if ProcessInfo.processInfo.arguments.contains("-previewUnknown") {
            return PickupCardModel(
                primaryCode: "13-3-1013",
                station: "同城急送 · 文一路",
                carrier: "闪送",
                totalCount: 4
            )
        }
        return PickupCardModel(
            primaryCode: "27-2-0143",
            station: "杭州西湖区文三路 118 号店",
            carrier: "菜鸟驿站",
            totalCount: 6
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.11, blue: 0.24),
                    Color(red: 0.05, green: 0.05, blue: 0.09)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            IslandExpandedLayout(
                card: card,
                simulateCameraRow: true
            )
            .frame(width: 362)
            .background(Color.black, in: .rect(cornerRadius: 44, style: .continuous))
            .padding(.top, 14)
        }
    }
}
#endif
