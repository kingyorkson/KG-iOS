import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Standby", systemImage: "rectangle.grid.2x2") }

            DevicesView()
                .tabItem { Label("Devices", systemImage: "tv") }

            PacksView()
                .tabItem { Label("Packs", systemImage: "square.stack.3d.up") }

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(SSTheme.accent)
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            store.reloadBatteryNow()
            Task { await store.refreshLanIPs() }
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(SSTheme.text)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(SSTheme.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(SSTheme.line, lineWidth: 1))
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: toast) {
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        withAnimation { store.toast = nil }
                    }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toast)
    }
}
