import Foundation
import Combine

/// Keeps the existing defaults keys so upgrades preserve application rules.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum RuleMode: String, CaseIterable, Identifiable {
        case excludeApps, includeApps
        var id: String { rawValue }
        var title: String {
            self == .excludeApps ? "All apps except those listed" : "Only the apps listed"
        }
    }

    enum AppQuitAction: String, CaseIterable, Identifiable {
        case quit
        case forceQuit
        case keepRunning

        var id: String { rawValue }

        var title: String {
            switch self {
            case .quit: return "Quit"
            case .forceQuit: return "Force Quit"
            case .keepRunning: return "Keep Running"
            }
        }

        var shortTitle: String {
            switch self {
            case .quit: return "Quit"
            case .forceQuit: return "Force Quit"
            case .keepRunning: return "Background"
            }
        }

        var detail: String {
            switch self {
            case .quit: return "Quits normally when its last window closes"
            case .forceQuit: return "Tries a normal quit, then force quits if still running"
            case .keepRunning: return "Allows running in the background after closing"
            }
        }
    }

    @Published var showMenuBarIcon: Bool { didSet { save() } }
    @Published var ruleMode: RuleMode { didSet { save() } }
    @Published var closeDelay: Int { didSet { save() } }
    @Published var applicationPaths: [String] {
        didSet { defaults.set(applicationPaths, forKey: "SwiftQuitExcludedApps") }
    }
    @Published var appActions: [String: AppQuitAction] {
        didSet { saveAppActions() }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let old = defaults.dictionary(forKey: "SwiftQuitSettings") as? [String: String] ?? [:]
        showMenuBarIcon = old["menubarIconEnabled"] != "false"
        ruleMode = RuleMode(rawValue: old["excludeBehaviour"] ?? "") ?? .excludeApps
        closeDelay = max(1, Int(old["closeDelay"] ?? "") ?? 2)
        var seen = Set<String>()
        applicationPaths = (defaults.stringArray(forKey: "SwiftQuitExcludedApps") ?? []).filter { seen.insert($0).inserted }

        let rawActions = defaults.dictionary(forKey: "SwiftQuitAppActions") as? [String: String] ?? [:]
        var parsedActions: [String: AppQuitAction] = [:]
        for (path, rawValue) in rawActions {
            if let action = AppQuitAction(rawValue: rawValue), action != .quit {
                parsedActions[path] = action
            }
        }
        appActions = parsedActions
    }

    func quitAction(for path: String) -> AppQuitAction {
        appActions[path] ?? .quit
    }

    func setQuitAction(_ action: AppQuitAction, for path: String) {
        if action == .quit {
            appActions.removeValue(forKey: path)
        } else {
            appActions[path] = action
        }
    }

    /// Returns the quit action to execute when an app's last window closes,
    /// or `nil` when the app should remain running in the background.
    func effectiveQuitAction(for path: String) -> AppQuitAction? {
        switch ruleMode {
        case .excludeApps:
            return applicationPaths.contains(path) ? nil : .quit
        case .includeApps:
            guard applicationPaths.contains(path) else { return nil }
            let action = quitAction(for: path)
            return action == .keepRunning ? nil : action
        }
    }

    func removeApplication(at path: String) {
        applicationPaths.removeAll { $0 == path }
        appActions.removeValue(forKey: path)
    }

    func clearApplications() {
        applicationPaths.removeAll()
        appActions.removeAll()
    }

    private func save() {
        var values = defaults.dictionary(forKey: "SwiftQuitSettings") as? [String: String] ?? [:]
        values["menubarIconEnabled"] = String(showMenuBarIcon)
        values["excludeBehaviour"] = ruleMode.rawValue
        values["closeDelay"] = String(closeDelay)
        defaults.set(values, forKey: "SwiftQuitSettings")
    }

    private func saveAppActions() {
        let serialized = appActions.reduce(into: [String: String]()) { result, entry in
            if entry.value != .quit {
                result[entry.key] = entry.value.rawValue
            }
        }
        defaults.set(serialized, forKey: "SwiftQuitAppActions")
    }
}
