import ShuntCore
import SwiftUI

@main
struct ShuntbarApp: App {
    @State private var store: PoolStore

    init() {
        #if DEBUG
        DebugLaunch.applySeed()
        #endif
        // The app polls only while it is in the foreground (RootView
        // starts and stops the loop on scene phase changes).
        _store = State(initialValue: PoolStore(
            defaults: SharedSettings.defaults,
            loadToken: { SharedSettings.keychain.loadToken() },
            autoRefresh: false
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView(store: store)
        }
    }
}

struct RootView: View {
    let store: PoolStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsSettings = false
    @State private var showsWidgetPreview = false

    var body: some View {
        NavigationStack {
            PoolScreen(store: store, showsSettings: $showsSettings)
                .navigationDestination(isPresented: $showsWidgetPreview) {
                    #if DEBUG
                    WidgetPreviewScreen()
                    #endif
                }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsScreen { store.refreshNow() }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                store.startAutoRefresh()
            } else {
                store.stopAutoRefresh()
            }
        }
        .onAppear {
            #if DEBUG
            switch DebugLaunch.screen {
            case "settings": showsSettings = true
            case "widgets": showsWidgetPreview = true
            default: break
            }
            #endif
        }
    }
}
