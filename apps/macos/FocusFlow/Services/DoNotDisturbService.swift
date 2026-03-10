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
        guard let url = URL(string: deeplink) else { return false }

        let previousFrontApp = NSWorkspace.shared.frontmostApplication

        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.open(
            [url],
            withApplicationAt: URL(fileURLWithPath: "/Applications/Raycast.app"),
            configuration: config,
            completionHandler: nil
        )

        guard let previousFrontApp else { return true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            previousFrontApp.activate(options: [])
        }
        return true
    }

    private func runShortcut(named name: String) {
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        guard let url = URL(string: "shortcuts://run-shortcut?name=\(encoded)") else { return }
        NSWorkspace.shared.open(url)
    }
}
