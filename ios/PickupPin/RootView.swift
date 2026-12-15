import SwiftUI
import UIKit

/// 应用外壳：三个 Tab（取件码 / 统计 / 设置），
/// 外加「启动即读剪贴板」这条自动化入口。
struct RootView: View {
    @State private var store = PickupStore.shared
    /// 上一次读过的剪贴板内容：同一段文字不重复识别，也省掉一次系统粘贴确认
    @State private var lastClipboardText = ""
    /// 默认落在「取件码」；调试参数 -tab 1 / -tab 2 方便直接截统计或设置
    @State private var tab: Int = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-tab"), index + 1 < args.count,
           let value = Int(args[index + 1]) {
            return value
        }
        #endif
        return 0
    }()
    @State private var settings = AppSettings.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("取件码", systemImage: "shippingbox.fill") }
                .tag(0)

            if !settings.hideStats {
                StatsView()
                    .tabItem { Label("统计", systemImage: "chart.bar.fill") }
                    .tag(1)
            }

            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .tint(settings.homeColor.color)
        .preferredColorScheme(settings.mode.colorScheme)
        // 减弱动画：整屏关掉过场与隐式动画
        .transaction { transaction in
            if settings.reduceMotion {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .task {
            // 统计页被隐藏时，别把选中项留在不存在的标签上
            if settings.hideStats && tab == 1 { tab = 0 }
            await bootstrap()
        }
        .onChange(of: settings.hideStats) { _, hidden in
            if hidden && tab == 1 { tab = 0 }
        }
        .onChange(of: scenePhase) { _, phase in
            // 从后台切回来也算「打开 App」，剪贴板里换了新内容就顺手收下
            guard phase == .active else { return }
            Task { await autoIngestClipboard() }
            // 后台起岛失败（或用户装完新包）时，回到前台补一次，岛就会亮起来
            Task { await PickupActivity.shared.sync(store.pendingItems) }
        }
    }

    // MARK: 启动

    private func bootstrap() async {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments

        // 模拟器里没法按操作按钮：先灌一份演示数据，再走一遍真实识别链路
        if args.contains("-demoSeed") {
            store.seedIfEmpty(DemoSeed.items())
        }
        if args.contains("-demoBrands") {
            store.seedIfEmpty(DemoSeed.brandItems())
        }
        if args.contains("-demoBrandsTail") {
            var tail = DemoSeed.brandItems().filter {
                ["百世快递", "丰巢", "妈妈驿站"].contains($0.carrier)
            }
            // 顺便验一下「认不出的快递」的兜底图标
            tail.append(PickupItem(code: "13-3-1013", station: "同城急送 · 文一路", carrier: "闪送",
                                   confidence: 0.8, createdAt: Date()))
            store.seedIfEmpty(tail)
        }
        if args.contains("-demoIngest") {
            _ = await store.ingest(ocrText: """
            菜鸟驿站
            杭州西湖区文三路 118 号店
            取件码
            27-2-0143
            请于今日 21:00 前取件
            """)
            return
        }
        // simctl pbcopy 在部分 Xcode 版本上灌不进模拟器剪贴板，
        // 这个开关改成让 App 自己写一份，用来验证「读剪贴板 → 自动新增」这条链路：
        // xcrun simctl launch booted com.rosydawn.pickuppin -seedClipboard
        if args.contains("-seedClipboard") {
            UIPasteboard.general.string = """
            菜鸟驿站
            杭州西湖区文三路 118 号店
            取件码 27-2-0143
            请于今日 21:00 前取件
            """
        }
        // 真实短信原文：品牌在【】里、站点点名在句子中间、后面跟一长串地址
        if args.contains("-seedTuxiSms") {
            UIPasteboard.general.string = "【兔喜生活】您有包裹已到达白马尊邸店，取件码为22-4-5109，地址:墩池路金禹社区附近27米白马尊邸16-1商铺"
        }
        // 走「截图 → Vision OCR → 解析」这条真链路：先往相册塞一张图再启动
        if args.contains("-ocrLatestScreenshot") {
            if let capture = try? await ScreenshotScanner.latestScreenshot(maxAge: 3600) {
                _ = await store.ingest(ocrText: capture.text)
            }
            return
        }
        // 跑 Intent 的真实路径：把一张图片文件当成快捷指令传进来的截图
        if let index = args.firstIndex(of: "-ocrImage"), index + 1 < args.count {
            let path = args[index + 1]
            do {
                let data = try Data(contentsOf: URL(fileURLWithPath: path))
                let capture = try await ScreenshotScanner.recognize(imageData: data)
                NSLog("[ocrImage] OCR\n%@", capture.text)
                _ = await store.ingest(ocrText: capture.text)
            } catch {
                NSLog("[ocrImage] failed: %@", "\(error)")
            }
            return
        }
        // 反向用例：剪贴板里是无关文字，应该什么都不发生
        if args.contains("-seedJunk") {
            UIPasteboard.general.string = "中午吃什么？楼下那家面馆好像关门了"
        }
        // 直接把待取件钉到灵动岛，省掉手动点详情页那一步（模拟器里没法按操作按钮）
        if args.contains("-pinDemo") {
            await PickupActivity.shared.sync(store.pendingItems)
        }
        // 验证「兔喜生活」这个品牌分类：塞一条待取件再钉岛
        if args.contains("-demoTuxi") {
            await store.add(
                PickupItem(
                    code: "8-2-3017",
                    station: "兔喜生活 文一路店",
                    carrier: "兔喜生活",
                    confidence: 1
                )
            )
            await PickupActivity.shared.sync(store.pendingItems)
        }
        if args.contains("-alertIsland") {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await PickupActivity.shared.flashAlertForPreview()
        }
        #endif
        await autoIngestClipboard()
    }

    /// 启动 / 回前台自动读一次剪贴板。剪贴板里大部分时候是无关文字，
    /// 所以只在真解析出取件码时才落库，认不出来就安静收场。
    private func autoIngestClipboard() async {
        let board = UIPasteboard.general
        guard board.hasStrings,
              let text = board.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text != lastClipboardText else { return }
        lastClipboardText = text
        await store.ingest(ocrText: text, silentWhenEmpty: true)
    }
}

// MARK: - 演示数据

#if DEBUG
/// 只为截图和跑通界面准备的假数据，分布故意做得像用了一个月的样子。
enum DemoSeed {
    /// 截图用：每个快递品牌各一条待取，检查品牌图在卡片上的实际观感
    static func brandItems() -> [PickupItem] {
        let now = Date()
        let brands: [(String, String, String)] = [
            ("1-1-1001", "菜鸟驿站 · 文三路店", "菜鸟速递"),
            ("2-2-1002", "顺丰速运 · 西湖点", "顺丰速运"),
            ("3-3-1003", "中通快递 · 古荡店", "中通快递"),
            ("4-4-1004", "圆通速递 · 翠苑店", "圆通速递"),
            ("5-5-1005", "申通快递 · 拱墅店", "申通快递"),
            ("6-6-1006", "韵达快递 · 三墩店", "韵达快递"),
            ("7-7-1007", "中国邮政 · 留下支局", "中国邮政"),
            ("8-8-1008", "德邦快递 · 转塘店", "德邦快递"),
            ("9-9-1009", "极兔速递 · 滨江店", "极兔速递"),
            ("10-10-1010", "百世快递 · 余杭店", "百世快递"),
            ("11-1-1011", "丰巢智能柜 · 翠苑店", "丰巢"),
            ("12-2-1012", "妈妈驿站 · 拱墅店", "妈妈驿站")
        ]
        return brands.enumerated().map { index, item in
            PickupItem(code: item.0, station: item.1, carrier: item.2,
                       confidence: 0.9, createdAt: now.addingTimeInterval(Double(-120 * (index + 1))))
        }
    }

    static func items() -> [PickupItem] {
        let now = Date()
        var out: [PickupItem] = []

        let mine: [(String, String, String)] = [
            ("6-1-5108", "恒大御府二期店", "菜鸟驿站"),
            ("10-4-6008", "恒大御府一期店", "顺丰速运"),
            ("A2-308", "杭州西湖区文三路 118 号店", "菜鸟驿站"),
            ("1-2-8899", "丰巢智能柜 · 翠苑店", "丰巢")
        ]
        for (index, item) in mine.enumerated() {
            out.append(
                PickupItem(
                    code: item.0,
                    station: item.1,
                    carrier: item.2,
                    confidence: 0.92,
                    createdAt: now.addingTimeInterval(Double(-3600 * (index + 1)))
                )
            )
        }

        out.append(PickupItem(code: "3-3-1-9", station: "妈妈驿站 拱墅店", carrier: "妈妈驿站",
                              confidence: 0.9, createdAt: now.addingTimeInterval(-7200), owner: "我"))
        out.append(PickupItem(code: "2-2-8801", station: "成都新都大丰 菜鸟驿站", carrier: "菜鸟驿站",
                              confidence: 0.88, createdAt: now.addingTimeInterval(-10800), owner: "我"))

        // 历史已取：本月密集一批，再往前摊开，曲线才有起伏
        let monthsAgo = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                         1, 1, 1, 1, 1, 1, 1, 1, 1,
                         2, 2, 2, 2, 2, 2,
                         3, 3, 3, 3,
                         4, 4, 4,
                         5, 5]
        for (index, months) in monthsAgo.enumerated() {
            let date = Calendar.current.date(
                byAdding: .month,
                value: -months,
                to: now.addingTimeInterval(Double(-86400 * (index % 21 + 1)))
            ) ?? now
            out.append(
                PickupItem(
                    code: "9-\(index + 1)-10\(index)",
                    station: index % 3 == 0 ? "恒大御府二期店" : "杭州西湖区文三路 118 号店",
                    carrier: index % 2 == 0 ? "菜鸟驿站" : "顺丰速运",
                    confidence: 0.9,
                    createdAt: date,
                    status: .taken,
                    takenAt: date
                )
            )
        }

        return out
    }
}
#endif
