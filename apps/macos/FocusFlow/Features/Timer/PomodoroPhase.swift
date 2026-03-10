import Foundation
import SwiftUI

enum PomodoroPhase {
    case focus
    case shortBreak

    var title: String {
        switch self {
        case .focus: return "Focus"
        case .shortBreak: return "Break"
        }
    }

    var tint: Color {
        switch self {
        case .focus: return .red
        case .shortBreak: return .blue
        }
    }

    var symbol: String {
        switch self {
        case .focus: return "target"
        case .shortBreak: return "cup.and.saucer"
        }
    }

    var subtitle: String {
        switch self {
        case .focus: return "Protect your attention"
        case .shortBreak: return "Reset before the next sprint"
        }
    }
}
