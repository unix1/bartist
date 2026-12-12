import SwiftUI

private enum RootTab {
    case trains
    case map
    case settings
}

struct RootView: View {
    @AppStorage("bartist.appearance") private var appearance = Appearance.system
    @State private var tab = RootTab.trains
    @State private var wideLandscape = false
    @State private var openedStation: String?
    @State private var openNonce = 0

    var body: some View {
        TabView(selection: $tab) {
            TrainsView(isSelected: tab == .trains, openedStation: openedStation, openNonce: openNonce)
                .tabItem {
                    Label("Trains", systemImage: "tram.fill")
                }
                .tag(RootTab.trains)
            MapView()
                .tabItem {
                    Label("Map", systemImage: "map")
                }
                .tag(RootTab.map)
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(RootTab.settings)
        }
        .preferredColorScheme(appearance.colorScheme)
        .onOpenURL { url in
            guard let code = BartSettings.stationCode(from: url) else { return }
            tab = .trains
            openedStation = code
            openNonce += 1
        }
        .onAppear { appearance.applyToWindows() }
        .onChange(of: appearance) { _, next in
            next.applyToWindows()
        }
        .environment(\.isWideLandscape, wideLandscape)
        .background {
            GeometryReader { proxy in
                let wide = proxy.size.width > proxy.size.height
                Color.clear
                    .onChange(of: wide, initial: true) { _, next in
                        wideLandscape = next
                    }
            }
        }
    }
}
