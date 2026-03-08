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
            NSWorkspace.shared.open(url)
        }
    }

    func complete() {
        guard let url = URL(string: "raycast://focus/complete") else { return }
        NSWorkspace.shared.open(url)
    }
}
