import NovaCore
import SwiftUI

@main
struct NovaEQApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(state)
        } label: {
            MenuBarLabel(state: state)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    @ObservedObject var state: AppState

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: state.connected ? "headphones" : "headphones.slash")
            if state.settings.headsetConnected == true, let percent = state.settings.headsetBattery {
                Text("\(percent)%").monospacedDigit()
            }
        }
    }
}
