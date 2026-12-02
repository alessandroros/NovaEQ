import AppKit
import NovaCore
import SwiftUI

@main
struct NovaEQApp: App {
    @StateObject private var state = AppState.shared

    init() {
        // `--window` also shows the panel in a normal window (design work, screenshots)
        if CommandLine.arguments.contains("--window") {
            DispatchQueue.main.async { PreviewWindow.show() }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(state)
        } label: {
            MenuBarLabel(state: state)
        }
        .menuBarExtraStyle(.window)
    }
}

/// The menu bar item: headphones + a two-line widget (noise mode over battery),
/// rendered to a template image so macOS tints it like any other status item.
struct MenuBarLabel: View {
    @ObservedObject var state: AppState

    var body: some View {
        Image(nsImage: render())
    }

    private func render() -> NSImage {
        let s = state.settings
        let headsetOn = state.connected && s.headsetConnected == true
        let widget = MenuBarWidget(
            connected: state.connected,
            top: headsetOn ? modeLabel(s.noiseMode) : nil,
            bottom: headsetOn ? s.headsetBattery.map { "\($0)%" } : nil
        )
        let renderer = ImageRenderer(content: widget)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage(systemSymbolName: "headphones", accessibilityDescription: nil)!
        image.isTemplate = true
        return image
    }

    private func modeLabel(_ mode: NovaSettings.NoiseMode?) -> String {
        switch mode {
        case .anc?: return "ANC"
        case .transparency?: return String(localized: "Transp.")
        case .off?: return String(localized: "Off")
        case nil: return "NOVA"
        }
    }
}

struct MenuBarWidget: View {
    let connected: Bool
    let top: String?
    let bottom: String?

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: connected ? "headphones" : "headphones.slash")
                .font(.system(size: 13, weight: .medium))
            if let top, let bottom {
                VStack(alignment: .leading, spacing: -2) {
                    Text(verbatim: top.uppercased())
                        .font(.system(size: 7, weight: .bold))
                    Text(verbatim: bottom)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                }
            }
        }
        .foregroundStyle(.black)
        .frame(height: 18)
        .fixedSize()
    }
}

/// A plain window hosting the panel (only with `--window`).
@MainActor
enum PreviewWindow {
    private static var window: NSWindow?

    static func show() {
        let args = CommandLine.arguments
        let host = NSHostingView(rootView: PanelView(showingSettings: args.contains("--settings"))
            .environmentObject(AppState.shared))
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "NovaEQ"
        w.contentView = host
        w.isReleasedWhenClosed = false
        w.center()
        w.makeKeyAndOrderFront(nil)
        window = w
        NSApp.activate(ignoringOtherApps: true)
        // `--snapshot <file.png>` saves the window content and quits (design checks without screen recording)
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            let path = args[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                w.setContentSize(host.fittingSize)
                host.layoutSubtreeIfNeeded()
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                }
                NSApp.terminate(nil)
            }
        }
    }
}
