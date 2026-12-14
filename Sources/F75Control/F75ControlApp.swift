import AppKit
import SwiftUI

@main
struct F75ControlApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var model = AppModel.shared

    init() {
        // Menu bar only: no Dock icon, even when run outside the .app bundle.
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView().environmentObject(model)
        } label: {
            Image(systemName: model.connected ? "keyboard.fill" : "keyboard")
        }
        .menuBarExtraStyle(.window)
    }
}

/// `--janela` also shows the panel in a normal window.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard CommandLine.arguments.contains("--janela") else { return }
        MainActor.assumeIsolated {
            let host = NSHostingController(rootView: ContentView().environmentObject(AppModel.shared))
            let w = NSWindow(contentViewController: host)
            w.title = "F75 Control"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.center()
            w.makeKeyAndOrderFront(nil)
            window = w
        }
    }
}
