# 取件噜 · PickupPin

按下 iPhone 的操作按钮 → 截屏识屏 → 自动从画面里抽出取件码 → 钉到灵动岛和锁屏。

解析核心是 Rust，界面是 SwiftUI，材质是 iOS 27 的液态玻璃。

![锁屏取件卡](preview/card-lock-screen.png)

## 它怎么跑通的

操作按钮本身不能识屏，它能做的是「运行一条快捷指令」。所以整条链路是这样接的：

```
长按操作按钮
  └─ 快捷指令：截屏 → 从图像中提取文本（Live Text）
        └─ App Intent「钉住取件码」（文本入参，App 不出前台）
              └─ Rust 核心：OCR 文本 → 取件码 + 驿站
                    └─ ActivityKit：更新 Live Activity
                          └─ 灵动岛紧凑态 / 展开态 + 锁屏横幅
```

关键点：

- **识屏放在快捷指令里**。iOS 不允许后台 App 自己截屏，但 `截屏` + `从图像中提取文本` 两个系统操作可以自由组合，这是唯一不需要用户手动复制粘贴的路径。
- **App Intent 在后台跑完**（`openAppWhenRun = false`），按完按钮不弹 App，岛直接变。
- **解析全在本地**。Rust 编译成静态库，截图和文本都不出设备。

## 目录

```
rust/PickupCore/        Rust 解析核心（零第三方依赖，cargo test 覆盖 10 个用例）
  src/parser.rs         全角归一化、结构判定、关键词打分、驿站抽取
  src/lib.rs            C ABI：pcr_parse_ocr / pcr_free / pcr_version
  include/              头文件 + module.modulemap（Swift 侧直接 import PickupCore）
scripts/build-rust.sh   交叉编译 → ios/Frameworks/PickupCore.xcframework
scripts/make-assets.py  从一张纸箱图生成 imageset 与 App 图标
ios/
  project.yml           XcodeGen 工程描述（.xcodeproj 由它生成，别手改）
  Shared/               两个 target 共用的模型、卡片视图、玻璃样式
  PickupPin/            App：主界面、仓库、Live Activity 控制、App Intent
  PickupPinWidget/      Widget Extension：灵动岛与锁屏横幅
  Support/              Info.plist
tools/render_card/      离屏渲染出图工具（文首那张锁屏卡就是它出的）
```

## 构建

前置：Xcode 27+（iOS 26/27 SDK）、Rust（`rustup`）、XcodeGen。

```bash
# 1. Rust 核心 → XCFramework
./scripts/build-rust.sh

# 2. 生成工程并打开
cd ios && xcodegen generate && open PickupPin.xcodeproj
```

在 Xcode 里选自己的 Team 和真机，Run 即可。App 用了实时活动，但**不需要 App Groups、不需要推送证书**——Live Activity 的状态跟着 activity 自己走，因此免费开发者账号也能装。

改了 Rust 代码后重跑 `./scripts/build-rust.sh`，然后 Clean Build。

## 发版

版本号只有一处真源：`ios/project.yml` 的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`。改完推到 main，`.github/workflows/release.yml` 会接着做完剩下的事：

1. 读版本号；`v<版本>` 已经在远端就整条流程跳过——重复推送不会重复发版。
2. 用上一个 tag 到 HEAD 之间的提交信息拼出这次的改动清单。
3. 打 annotated tag 并推到远端。
4. `gh release create` 建 Release；`dist/QuJianLu-<版本>.ipa` 存在就顺手作为附件传上去。
5. 把这段日志插进 `CHANGELOG.md` 顶部并提交（带 `[skip ci]`，不会再触发一轮）。

所以本地只要三步：

```bash
# 1. 改 ios/project.yml 里的 MARKETING_VERSION / CURRENT_PROJECT_VERSION
# 2. 打一个未签名 IPA 放进 dist/（可选，没有就只发 tag 和日志）
xcodebuild -project ios/PickupPin.xcodeproj -scheme PickupPin -sdk iphoneos \
  -configuration Release -derivedDataPath /tmp/pinarchive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
rm -rf /tmp/ipastage && mkdir -p /tmp/ipastage/Payload
cp -R /tmp/pinarchive/Build/Products/Release-iphoneos/PickupPin.app /tmp/ipastage/Payload/
(cd /tmp/ipastage && zip -qry -X "$OLDPWD/dist/QuJianLu-1.6.ipa" Payload)   # 版本号按需改
# 3. 提交推送
git add -A && git commit -m "feat: …；1.6" && git push
```

`ci.yml` 只跑便宜的部分：`cargo test --offline` 和「工程文件里的版本号是否齐全」。整包编译留在本地和发版时做——跑在 GitHub 的 macOS runner 上太贵也太慢。

## 跑起来之后

1. 打开「快捷指令」，新建一条：
   - `截屏`（系统操作，把画面作为图片变量往下传）
   - `识屏取件码`（本 App 提供；把「截图」参数填成上一步的截屏结果）
2. 设置 → 操作按钮 → 快捷指令 → 选这条。

图不进相册、也不需要相册权限：Intent 直接拿 `IntentFile` 的字节在内存里跑 Vision，认完就丢。不填参数时会退回「相册最近一张截图」兜底，那条才需要授权。

这个 Intent 遵循 `LiveActivityIntent`——后台（快捷指令里）起岛只能走这条路，普通 AppIntent 会被 `ActivityAuthorizationError.visibility`（Target is not foreground）拒掉。`PickupActivity.sync` 会返回 `.started / .updated / .disabled / .failed(reason)`，弹窗按真实结果说话；切回前台时 `RootView` 也会补一次 sync。
3. 遇到取件码页面（驿站短信、菜鸟/丰巢小程序、快递 App 都行），长按操作按钮。屏幕闪一下，岛上升起取件码。

另外，**识屏入口有两个**：`钉住取件码`（文本进）和 `识屏取件码`（`IntentFile` 图片进，内存里 OCR；没传图才去翻相册兜底），后者是操作按钮的主链路，详情见 `docs/shortcut-setup.md`。

**打开 App（含从后台切回前台）会自动读一次剪贴板**：里面正好是取件短信/取件页文字，就直接收下并上岛；是无关文字则完全静默，不动界面上的任何状态。同一段剪贴板内容只处理一次。注意首次读取时系统会弹「允许粘贴」，这是 iOS 对剪贴板访问的硬性要求，代码里绕不过去。

模拟器里没有操作按钮，用启动参数直接走一遍识别链路：

```bash
xcrun simctl launch booted com.rosydawn.pickuppin -demoIngest     # 注入示例 OCR 文本
xcrun simctl launch booted com.rosydawn.pickuppin -seedClipboard  # 先写剪贴板再自动识别（验证自动链路）
xcrun simctl launch booted com.rosydawn.pickuppin -seedJunk       # 反向用例：剪贴板是无关文字，应当无反应
xcrun simctl launch booted com.rosydawn.pickuppin -seedTuxiSms    # 兔喜短信原文（站点点名在句子中间）回归用例
xcrun simctl launch booted com.rosydawn.pickuppin -ocrLatestScreenshot  # 兜底链路：取相册最新截图 → OCR → 上岛（需先 grant photos）
xcrun simctl launch booted com.rosydawn.pickuppin -ocrImage /path/to/shot.png  # 主链路：把这张图当成快捷指令传进来的截图（无需相册权限）
```

## 界面结构

照 App Store 上的《取件喵》做的三段式外壳，底色与卡片全局液态玻璃：

- **取件码**：自绘大标题行（34pt 标题 + 右侧「+」圆形玻璃按钮）+ 两张**液态玻璃统计卡**（待取 / 本月已取）+「待取件」两列网格 +「所有取件码 ›」小节标题和一串大行卡（左边大号品牌图标、中间取件码 + 快递名、右边驿站 + 待取/已取日期）。识别入口只有右上角那颗「+」，不再有悬浮按钮。
- **品牌图标**：卡片左上角直接用各家快递/驿站的品牌图标（方形 App 图标观感）：菜鸟速递、顺丰、京东、中通、圆通、申通、韵达、中国邮政、德邦、极兔、百世、丰巢、妈妈驿站，资源在 `Shared/Assets.xcassets/brand-*.imageset`（App 与 Widget 共用，灵动岛里贴的是同一张图）；认不出的快递贴一张纸箱图（`brand-unknown`，透明底），不额外铺底色和描边。图标尺寸跟着卡片层级走：待取网格 34pt、列表行 38pt、详情 34pt、大行卡 54pt。
- **统计**：本月取件 / 累计取件 / 周均取件 / 最常用快递四格 + 「月度趋势」折线面积图（Swift Charts）。
- **设置**：自绘 34pt 大标题（和首页同一套间距，不走导航栏大标题）+ 分组卡片 + 彩色图标行，卡片底是 `#1B1D26`；顺序是「快捷指令识别 / 取件提醒」→「外观与显示 / 实时活动（灵动岛）/ 所有取件码」→「推荐给朋友 / 常见问题 / 用户反馈」→「清空所有取件码」→「版本 / 识别内核 / 数据」。
- **外观与显示**：外观模式（跟随系统 / 浅色 / 深色，Menu 切换，整屏即时生效）、主页颜色（6 套强调色，带动背景光晕）、App 图标（展示当前图标）、语言；下面四个开关——减弱动画（整屏关掉过场动画）、减弱玻璃效果（卡片退成实底）、隐藏统计页（底部只留「取件码 / 设置」两个标签）、简洁模式（隐藏整个标签栏只留取件页，左上角留了齿轮回设置）。

深浅色靠 `PickupStyle` 里一组自适应语义色（`text` / `canvas` / `subtle` / `cardFill` / `fieldFill`）＋ `AppBackdrop` 的两套渐变，业务视图里不写死白色。

下钻与弹层：`ShortcutSetupView`（截屏 + 识屏两步配置引导）、`AllCodesView`（全部码 + 待取/已取/已过期筛选）、`PickupDetailView`（大码 + 元信息 + 钉到灵动岛/复制/标记已取/删除）、`AddPickupView`（粘贴识别 + 手动录入）。

截图调试参数（仅 Debug 生效，用来在模拟器里直达某一页截图）：

```bash
-demoSeed                        # 灌一份演示数据（6 条待取 + 37 条历史已取）
-tab 0|1|2                      # 直接落在 取件码 / 统计 / 设置
-pushShortcut | -pushAll | -pushAppearance   # 设置页直接压到对应下钻页
-openDetail | -openAdd | -openAll   # 首页直接弹出详情 / 添加面板 / 所有取件码
-theme dark|light|system        # 指定外观，只影响本次启动（不写回设置）
-pinDemo                         # 直接把待取件钉到灵动岛（模拟器里没法按操作按钮）
-previewIsland                   # 全屏画一遍展开态（复用 IslandExpandedContent），不碰真岛也能截版式
-alertIsland                     # 配合 -pinDemo，用带 alert 的更新让真岛自动展开，截真岛用
```

![App 首页](preview/ui-home.png)

## 几个刻意的取舍

**为什么 Rust 只做「字符串进、JSON 出」。**
解析逻辑天然适合 Rust（大量字符串切分、规则迭代、单测好写），但它和 UI 之间只需要一个动作。手写三个 C 函数比引入 UniFFI/swift-bridge 便宜得多，也更好在崩溃时定位。跨语言只有 JSON 一种格式，加字段不改绑定。

**为什么不用 App Group。**
Live Activity 由扩展进程渲染，但它拿到的是系统递过去的 `ContentState`，不需要读 App 的沙盒。省掉这个 entitlement 的直接收益是：免费账号也能装。

**为什么小组件里不用 `glassEffect`。**
App 内部满屏液态玻璃（卡片、按钮、滚动边缘渐隐都是系统材质）。但 Widget Extension 是静态快照渲染，`glassEffect` 在那里会退化成一块灰板。所以胶囊在 widget 里走等效的半透明描边胶囊（`PickupStyle.swift` 里的 `#if PICKUP_WIDGET`），视觉接近，渲染稳定。

**为什么 Live Activity 带 `staleDate`。**
系统对单条 Live Activity 有 8 小时上限，过了会自己收走。写死 8 小时而不是硬撑，是让「岛上的码自己消失」变成预期行为，而不是看起来像卡住了。

## 已知边界

- 操作按钮只有 iPhone 15 Pro 及之后的机型有；老机型可以把快捷指令挂到「轻点背面」。
- 快捷指令的「截屏」会闪一下屏幕，这是系统行为，绕不过。
- 解析认的是常见格式：`27-2-0143`（驿站货架码）、`83671290`（丰巢数字码）、带字母的单号；同一页多码会全部收下，分数最高的上岛。识别错了可以在 App 里点「原文」看 OCR 结果反推规则。
- Rust 静态库目前只打了 `arm64`（真机）和 `arm64-simulator`（Apple Silicon 上的模拟器）。Intel Mac 上跑模拟器需要再加 `x86_64-apple-ios-simulator` slice。
- 灵动岛展开态的外框圆角由系统绘制，App 改不了；整块内容都放在 `.bottom` 区（`Shared/IslandExpandedContent.swift`）：左边一张大品牌图，右边一列依次是品牌名、驿站名、短虚线、品牌橙大码 + 描边胶囊「标记已取件」（点一下走 `MarkTakenIntent`，不用开 App），不再跟摄像头那一行对齐。锁屏横幅不再自己铺深色底——iOS 26 外面已经是系统那层液态玻璃，里面再垫一张实底卡会出现两层圆角打架。品牌图放在 `ios/Shared/Assets.xcassets`，App 和 Widget 两个 target 都要引：Live Activity 是扩展进程在渲染，只塞进 App 的资源目录的话，岛上那个位置会是一块空白。`simctl io screenshot` 也拍不到灵动岛浮层，看岛上的内容要截模拟器窗口。

## 想继续改

- **多驿站分区**：`parser.rs` 里 `extract_stations` 已能返回整页所有站点，可以按站点分组展示。
- **过期提醒**：`ContentState` 加 `deadline`，展开态显示倒计时，配合 `staleDate` 自然衰减。
- **云端推送更新**：给 `Activity` 换 `pushType: .token`，用 APNs `liveactivity` 推送在驿站发短信时直接更新，不依赖用户按按钮。
