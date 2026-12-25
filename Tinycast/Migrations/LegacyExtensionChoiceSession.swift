import AppKit
import OSLog
import SwiftUI

/// Runs instead of `TinycastApp`, so nothing has touched the extensions it asks about yet.
@MainActor
final class LegacyExtensionChoiceSession {
    private static let logger = Logger(subsystem: "com.tinycast", category: "ExtensionCleanup")
    private let choice: LegacyExtensionChoice
    private let settings = AppSettings()
    private let appName = Bundle.main.appDisplayName
    private lazy var progress = MessageHUDController(
        settings: settings,
        presenter: HUDPresenter(
            anchor: .edgeInset(Theme.Size.hudEdgeOffset), dwell: Theme.Duration.messageHUD,
            screen: { .underCursor }))
    private var panel: DialogPanel?
    private var onChoose: ((Int) -> Void)?
    private var restoreTask: Task<Void, Never>?
    private lazy var rows = choice.installs.map {
        LegacyExtensionChoiceView.Row(title: $0.title, image: $0.icon.flatMap(NSImage.init(contentsOf:)))
    }

    private init(choice: LegacyExtensionChoice) {
        self.choice = choice
    }

    static func run(_ choice: LegacyExtensionChoice) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let session = LegacyExtensionChoiceSession(choice: choice)
        app.appearance = session.settings.appearance.nsAppearance
        Motion.isEnabled = session.settings.animationsEnabled
        Task { session.ask() }
        withExtendedLifetime(session) { app.run() }
    }

    private func ask() {
        let rollback = choice.rollback
        let keep: String
        var actions: [DialogAction] = []
        if let rollback {
            let version = rollback.release.version.description
            keep = String(
                localized: "Keep them to stay on version \(version) until native Tinycast extensions arrive.")
            actions.append(DialogAction(title: String(localized: "Keep Extensions")))
        } else {
            keep = String(localized: "No earlier beta is available. Quit to leave your extensions untouched.")
        }
        let removeIndex = actions.count
        actions.append(DialogAction(title: String(localized: "Remove Extensions"), role: .destructive))
        let quitIndex = actions.count
        actions.append(DialogAction(title: String(localized: "Quit"), role: .cancel))
        let remove =
            settings.iCloudSyncEnabled
            ? String(localized: "Remove them to delete them and their data from this Mac and iCloud.")
            : String(localized: "Remove them to delete them and their data from this Mac.")
        present(
            DialogRequest(
                title: String(localized: "Keep your Raycast extensions?"),
                message: String(
                    localized: """
                        Sorry, this version of \(appName) can’t run them. I’m building native Tinycast \
                        extensions that are more secure and use less memory.
                        """),
                symbol: "puzzlepiece.extension",
                actions: actions, defaultIndex: rollback == nil ? quitIndex : 0, cancelIndex: quitIndex),
            rows: rows,
            notes: [
                .init(symbol: "arrow.uturn.backward", text: keep),
                .init(symbol: "trash", text: remove)
            ]
        ) { [weak self] index in
            if index == removeIndex {
                self?.remove()
            } else if index == 0, let rollback {
                self?.restore(rollback)
            } else {
                NSApp.terminate(nil)
            }
        }
    }

    private func restore(_ rollback: LegacyExtensionChoice.Rollback) {
        let release = rollback.release
        let version = release.version.description
        let installer = UpdateInstaller(
            bundleURL: Bundle.main.bundleURL,
            stagingDirectory: AppPaths.caches().appending(path: "Updates", directoryHint: .isDirectory))
        progress.showProgress(
            message: String(localized: "Going back to \(appName) \(version)…"),
            onCancel: { [weak self] in self?.restoreTask?.cancel() })
        restoreTask = Task { [weak self] in
            do {
                let staged = try await installer.prepare(release) { _ in }
                try installer.install(staged)
                do {
                    try UpdateCheckStore.postponeChecks(until: LegacyExtensionChoice.updateChecksResume)
                } catch {
                    Self.logger.error("Cannot postpone update checks: \(error.localizedDescription)")
                }
                self?.relaunch()
            } catch {
                self?.progress.dismiss()
                if Task.isCancelled { self?.ask() } else { self?.reportFailure(error, rollback: rollback) }
            }
        }
    }

    private func remove() {
        LegacyExtensionChoice.confirmRemoval(in: .standard, includingICloud: settings.iCloudSyncEnabled)
        relaunch()
    }

    private func relaunch() {
        RelaunchRunner.relaunchAfterExit(Bundle.main.bundleURL)
        NSApp.terminate(nil)
    }

    private func reportFailure(_ error: any Error, rollback: LegacyExtensionChoice.Rollback) {
        let version = rollback.release.version.description
        let reason = [error.localizedDescription, (error as? LocalizedError)?.recoverySuggestion]
            .compactMap(\.self)
            .joined(separator: " ")
        present(
            DialogRequest(
                title: String(localized: "Couldn’t go back to version \(version)"),
                message: reason, symbol: "arrow.down.circle",
                tone: .danger,
                actions: [
                    DialogAction(title: String(localized: "Try Again")),
                    DialogAction(title: String(localized: "Download \(appName) \(version)")),
                    DialogAction(title: String(localized: "Back"), role: .cancel)
                ],
                defaultIndex: 0, cancelIndex: 2)
        ) { [weak self] index in
            switch index {
            case 0: self?.restore(rollback)
            case 1:
                NSWorkspace.shared.open(rollback.diskImage)
                NSApp.terminate(nil)
            default: self?.ask()
            }
        }
    }

    private func present(
        _ request: DialogRequest, rows: [LegacyExtensionChoiceView.Row] = [],
        notes: [LegacyExtensionChoiceView.Note] = [], onChoose: @escaping (Int) -> Void
    ) {
        let metrics = settings.interfaceSize.metrics
        let width = metrics.size.dialogWidth
        let host = NSHostingView(
            rootView: LegacyExtensionChoiceView(request: request, rows: rows, notes: notes) { [weak self] in
                self?.choose($0)
            }
            .environment(\.metrics, metrics)
            .motionScope())
        // Measure at the fixed width first: the message wraps, so height follows width.
        host.setFrameSize(NSSize(width: width, height: 0))
        host.setFrameSize(NSSize(width: width, height: host.fittingSize.height))
        let panel = DialogPanel(content: host, cornerRadius: metrics.radius.panel)
        // The only window of this launch, so it stays up while another app is active.
        panel.hidesOnDeactivate = false
        panel.onKey = { [weak self] key in
            switch key {
            case .cancel: self?.choose(request.cancelIndex)
            case .confirm: self?.choose(request.defaultIndex)
            case .increment, .decrement, .tab, .backtab: break
            }
        }
        self.panel = panel
        self.onChoose = onChoose
        panel.placeOnCursorScreen()
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
    }

    private func choose(_ index: Int) {
        guard let onChoose else { return }
        self.onChoose = nil
        panel?.onKey = nil
        panel?.orderOut(nil)
        panel = nil
        onChoose(index)
    }
}
