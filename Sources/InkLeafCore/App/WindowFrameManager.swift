import SwiftUI
import AppKit

/// Configures the macOS window with paper aesthetics, min size (760×580), default size (1000×760),
/// and automatic frame persistence across app launches.
public struct WindowConfigurator: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                configure(window: window)
            }
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                configure(window: window)
            }
        }
    }

    private func configure(window: NSWindow) {
        let autosaveName = "InkLeafMainWindow"
        window.minSize = NSSize(width: InkTheme.minWindowWidth, height: InkTheme.minWindowHeight)
        window.backgroundColor = InkTheme.nsPaperBackground
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .aqua)
        window.collectionBehavior.insert(.fullScreenPrimary)

        if window.frameAutosaveName != autosaveName {
            let restored = window.setFrameUsingName(autosaveName)
            if !restored {
                window.setContentSize(NSSize(width: InkTheme.defaultWindowWidth, height: InkTheme.defaultWindowHeight))
                window.center()
            }
            window.setFrameAutosaveName(autosaveName)
        }
    }
}
