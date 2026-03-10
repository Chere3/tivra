import AppKit
import Foundation

protocol RaycastFocusControlling {
    func start(goal: String, durationSeconds: Int, categories: String, mode: String)
    func complete()
}

struct RaycastFocusService: RaycastFocusControlling {
    func start(goal: String, durationSeconds: Int, categories: String, mode: String = "block") {
        var components = URLComponents(string: "raycast://focus/start")
        components?.queryItems = [
            .init(name: "goal", value: goal),
            .init(name: "duration", value: String(durationSeconds)),
            .init(name: "categories", value: categories),
            .init(name: "mode", value: mode)
        ]

        if let url = components?.url {
            openInBackground(url)
        }
    }

    func complete() {
        guard let url = URL(string: "raycast://focus/complete") else { return }
        openInBackground(url)
    }

    private func openInBackground(_ url: URL) {
        let previousFrontApp = NSWorkspace.shared.frontmostApplication

        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.open(
            [url],
            withApplicationAt: URL(fileURLWithPath: "/Applications/Raycast.app"),
            configuration: config,
            completionHandler: nil
        )

        // Raycast may still surface itself briefly; restore previous app focus.
        guard let previousFrontApp else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            previousFrontApp.activate(options: [])
        }
    }
}
