import SwiftUI

/// 外观与显示：参考 App 的二级页，上半是外观选项，下半是三个开关。
struct AppearanceSettingsView: View {
    @State private var settings = AppSettings.shared

    var body: some View {
        List {
            Section {
                HStack {
                    Text("外观模式")
                    Spacer()
                    Menu {
                        Picker("外观模式", selection: $settings.mode) {
                            ForEach(ThemeMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(settings.mode.label)
                                .foregroundStyle(PickupStyle.subtle)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PickupStyle.subtle.opacity(0.6))
                        }
                    }
                }

                NavigationLink {
                    HomeColorView()
                } label: {
                    HStack {
                        Text("主页颜色")
                        Spacer()
                        Circle()
                            .fill(settings.homeColor.color)
                            .frame(width: 14, height: 14)
                    }
                }

                NavigationLink {
                    AppIconView()
                } label: {
                    Text("App 图标")
                }

                HStack {
                    Text("语言")
                    Spacer()
                    Text("简体中文")
                        .foregroundStyle(PickupStyle.subtle)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PickupStyle.subtle.opacity(0.5))
                }
            }
            .listRowBackground(PickupStyle.cardFill)

            Section {
                Toggle("减弱动画", isOn: $settings.reduceMotion)
                Toggle("减弱玻璃效果", isOn: $settings.reduceGlass)
                Toggle("隐藏统计页", isOn: $settings.hideStats)
                Toggle("简洁模式", isOn: $settings.simpleMode)
            } footer: {
                Text("隐藏统计页只会去掉底部「统计」标签，取件码和设置仍在；简洁模式会隐藏整个底部标签栏，仅保留取件页面。")
            }
            .listRowBackground(PickupStyle.cardFill)
            .tint(settings.homeColor.color)
        }
        .scrollContentBackground(.hidden)
        .background(AppBackdrop())
        .navigationTitle("外观与显示")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 主页颜色：换强调色，顺带换背景那团光晕
struct HomeColorView: View {
    @State private var settings = AppSettings.shared

    var body: some View {
        List {
            Section {
                ForEach(HomeColor.allCases) { color in
                    Button {
                        settings.homeColor = color
                    } label: {
                        HStack(spacing: 14) {
                            Circle()
                                .fill(color.color)
                                .frame(width: 26, height: 26)
                            Text(color.label)
                                .foregroundStyle(PickupStyle.text)
                            Spacer()
                            if settings.homeColor == color {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(settings.homeColor.color)
                            }
                        }
                    }
                }
            } footer: {
                Text("影响底部标签栏强调色、快捷指令图标与背景光晕。")
            }
            .listRowBackground(PickupStyle.cardFill)
        }
        .scrollContentBackground(.hidden)
        .background(AppBackdrop())
        .navigationTitle("主页颜色")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// App 图标：模板只带一套图标，这里如实展示当前用的那张
struct AppIconView: View {
    var body: some View {
        List {
            Section {
                VStack(spacing: 14) {
                    Image("AppIconPreview")
                        .resizable()
                        .frame(width: 96, height: 96)
                        .clipShape(.rect(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(PickupStyle.cardStroke, lineWidth: 0.5)
                        )
                    Text("取件噜")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(PickupStyle.subtle)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            }
            .listRowBackground(PickupStyle.cardFill)
            Section {
            } footer: {
                Text("当前只打包了一套图标。要做多图标（比如深色/浅色两版），需要往工程里加 alternate icon 资源。")
            }
            .listRowBackground(PickupStyle.cardFill)
        }
        .scrollContentBackground(.hidden)
        .background(AppBackdrop())
        .navigationTitle("App 图标")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        AppearanceSettingsView()
    }
    .preferredColorScheme(.dark)
}
