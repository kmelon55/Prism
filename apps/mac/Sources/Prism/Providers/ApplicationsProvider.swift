import AppKit
import PrismCore
import PrismKit

/// Installed apps. The catalog rescans in the background each time the palette opens and keeps
/// serving the previous scan until the new one finishes.
@MainActor
final class ApplicationsProvider: PaletteProvider {
    let id = "applications"
    private var applications: [InstalledApplication] = []
    private var scan: Task<Void, Never>?
    private var hasLoaded = false
    /// Opens Settings → Commands filtered to the app, where it gets an alias, a hotkey or is turned off.
    var onConfigure: ((String) -> Void)?

    func reload() {
        guard scan == nil else { return }
        scan = Task {
            applications = await Task.detached(priority: .userInitiated) { ApplicationCatalog.scan() }.value
            hasLoaded = true
            scan = nil
        }
    }

    func results(for query: String) async -> [PaletteItem] {
        if !hasLoaded { await scan?.value }
        let labels = Labels()
        return applications.map { item($0, labels: labels) }
    }

    /// The same text on every row, looked up once per query instead of once per app.
    private struct Labels {
        let section = String(localized: "Applications", bundle: .module.prismLocalized)
        let accessory = String(localized: "Application", bundle: .module.prismLocalized)
        let open = String(localized: "Open Application", bundle: .module.prismLocalized)
        let reveal = String(localized: "Show in Finder", bundle: .module.prismLocalized)
        let copyPath = String(localized: "Copy Path", bundle: .module.prismLocalized)
        let configure = String(localized: "Configure Application", bundle: .module.prismLocalized)
    }

    private func item(_ application: InstalledApplication, labels: Labels) -> PaletteItem {
        let url = URL(filePath: application.path)
        var candidate = application.searchCandidate
        candidate.section = labels.section
        return PaletteItem(
            candidate: candidate,
            icon: .file(path: application.path),
            accessory: labels.accessory,
            actions: [
                PaletteAction(id: "open", title: labels.open, systemImage: "arrow.up.forward.app") {
                    _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                    return .dismiss
                },
                PaletteAction(id: "reveal", title: labels.reveal, systemImage: "folder",
                              shortcut: .init("r", modifiers: [.command, .shift])) {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                    return .dismiss
                },
                PaletteAction(id: "copy-path", title: labels.copyPath, systemImage: "doc.on.doc",
                              shortcut: .init("c", modifiers: [.command, .shift])) {
                    PasteService.copy(application.path)
                    return .notify(String(localized: "Copied to Clipboard", bundle: .module.prismLocalized))
                },
                PaletteAction(id: "configure", title: labels.configure,
                              systemImage: "slider.horizontal.3", shortcut: .init(",", modifiers: .command)) { [weak self] in
                    self?.onConfigure?(application.name)
                    return .dismiss
                },
            ]
        )
    }
}
