import SwiftUI
import AppKit
import InkLeafCore

final class InkLeafAppDelegate: NSObject, NSApplicationDelegate {
    var onOpenExternalFiles: (([URL]) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let epubURLs = urls.filter { $0.pathExtension.lowercased() == "epub" }
        guard !epubURLs.isEmpty else { return }
        onOpenExternalFiles?(epubURLs)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct InkLeafApp: App {
    @NSApplicationDelegateAdaptor(InkLeafAppDelegate.self) private var appDelegate
    @State private var libraryViewModel = LibraryViewModel()

    var body: some Scene {
        WindowGroup {
            MainView(libraryViewModel: libraryViewModel)
                .onAppear {
                    appDelegate.onOpenExternalFiles = { urls in
                        Task { @MainActor in
                            libraryViewModel.importFiles(urls: urls)
                        }
                    }
                }
        }
        .defaultSize(width: InkTheme.defaultWindowWidth, height: InkTheme.defaultWindowHeight)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(libraryViewModel.localization.t(.menuImportEPUB)) {
                    libraryViewModel.presentImportPanel()
                }
                .keyboardShortcut("o", modifiers: [.command])
            }
        }
    }
}
