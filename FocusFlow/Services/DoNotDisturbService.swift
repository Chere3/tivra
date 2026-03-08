import AppKit
import Foundation

protocol DNDControlling {
    func enable(shortcutName: String)
    func disable(shortcutName: String)
}

struct DoNotDisturbService: DNDControlling {
    func enable(shortcutName: String) {
        runShortcut(named: shortcutName)
    }

    func disable(shortcutName: String) {
        runShortcut(named: shortcutName)
    }

    private func runShortcut(named name: String) {
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        guard let url = URL(string: "shortcuts://run-shortcut?name=\(encoded)") else { return }
        NSWorkspace.shared.open(url)
    }
}
