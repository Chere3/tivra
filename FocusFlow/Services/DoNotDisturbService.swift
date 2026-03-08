import AppKit
import Foundation

protocol DNDControlling {
    func enable(shortcutName: String, deeplink: String?)
    func disable(shortcutName: String, deeplink: String?)
}

struct DoNotDisturbService: DNDControlling {
    func enable(shortcutName: String, deeplink: String?) {
        if runRaycastDeeplink(deeplink) { return }
        runShortcut(named: shortcutName)
    }

    func disable(shortcutName: String, deeplink: String?) {
        if runRaycastDeeplink(deeplink) { return }
        runShortcut(named: shortcutName)
    }

    @discardableResult
    private func runRaycastDeeplink(_ deeplink: String?) -> Bool {
        guard let deeplink, !deeplink.isEmpty else { return false }

        // Use `open -g` so Raycast handles the deeplink in background without stealing focus.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = ["-g", deeplink]

        do {
            try task.run()
            return true
        } catch {
            return false
        }
    }

    private func runShortcut(named name: String) {
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        guard let url = URL(string: "shortcuts://run-shortcut?name=\(encoded)") else { return }
        NSWorkspace.shared.open(url)
    }
}
