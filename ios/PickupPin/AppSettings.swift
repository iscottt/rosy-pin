import SwiftUI
import Observation

/// 外观模式：跟随系统 / 浅色 / 深色
enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// 主页色：只影响强调色与背景光晕，不改结构
enum HomeColor: String, CaseIterable, Identifiable {
    case indigo, violet, cyan, green, orange, pink

    var id: String { rawValue }

    var label: String {
        switch self {
        case .indigo: return "靛蓝"
        case .violet: return "紫罗兰"
        case .cyan: return "青蓝"
        case .green: return "松绿"
        case .orange: return "暖橙"
        case .pink: return "樱粉"
        }
    }

    var color: Color {
        switch self {
        case .indigo: return Color(red: 0.25, green: 0.36, blue: 0.95)
        case .violet: return Color(red: 0.55, green: 0.32, blue: 0.93)
        case .cyan: return Color(red: 0.16, green: 0.62, blue: 0.90)
        case .green: return Color(red: 0.16, green: 0.68, blue: 0.48)
        case .orange: return Color(red: 0.95, green: 0.53, blue: 0.22)
        case .pink: return Color(red: 0.93, green: 0.35, blue: 0.55)
        }
    }
}

/// 全局偏好：外观、主页色、减弱动画/玻璃、简洁模式。全部落 UserDefaults。
@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    private enum Key {
        static let mode = "appearance.mode"
        static let homeColor = "appearance.homeColor"
        static let reduceMotion = "appearance.reduceMotion"
        static let reduceGlass = "appearance.reduceGlass"
        static let simpleMode = "appearance.simpleMode"
        static let hideStats = "appearance.hideStats"
    }

    var mode: ThemeMode {
        didSet { Self.defaults.set(mode.rawValue, forKey: Key.mode) }
    }

    var homeColor: HomeColor {
        didSet { Self.defaults.set(homeColor.rawValue, forKey: Key.homeColor) }
    }

    var reduceMotion: Bool {
        didSet { Self.defaults.set(reduceMotion, forKey: Key.reduceMotion) }
    }

    var reduceGlass: Bool {
        didSet { Self.defaults.set(reduceGlass, forKey: Key.reduceGlass) }
    }

    /// 简洁模式：隐藏底部标签栏，只留取件页
    var simpleMode: Bool {
        didSet { Self.defaults.set(simpleMode, forKey: Key.simpleMode) }
    }

    /// 隐藏底部「统计」标签，标签栏只留取件码 / 设置
    var hideStats: Bool {
        didSet { Self.defaults.set(hideStats, forKey: Key.hideStats) }
    }

    private static let defaults = UserDefaults.standard

    init() {
        #if DEBUG
        // 截图用：-theme light / dark / system
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-theme"), index + 1 < args.count,
           let value = ThemeMode(rawValue: args[index + 1]) {
            mode = value
            homeColor = HomeColor(rawValue: Self.defaults.string(forKey: Key.homeColor) ?? "") ?? .indigo
            reduceMotion = Self.defaults.bool(forKey: Key.reduceMotion)
            reduceGlass = Self.defaults.bool(forKey: Key.reduceGlass)
            simpleMode = Self.defaults.bool(forKey: Key.simpleMode)
            hideStats = Self.defaults.bool(forKey: Key.hideStats)
            return
        }
        #endif
        mode = ThemeMode(rawValue: Self.defaults.string(forKey: Key.mode) ?? "") ?? .dark
        homeColor = HomeColor(rawValue: Self.defaults.string(forKey: Key.homeColor) ?? "") ?? .indigo
        reduceMotion = Self.defaults.bool(forKey: Key.reduceMotion)
        reduceGlass = Self.defaults.bool(forKey: Key.reduceGlass)
        simpleMode = Self.defaults.bool(forKey: Key.simpleMode)
        hideStats = Self.defaults.bool(forKey: Key.hideStats)
    }
}
