import Foundation

public enum TivraDebugLogCategory: String, Sendable {
    case frontmostApp = "FRONTMOST_APP"
    case idleState = "IDLE_STATE"
    case browserActivity = "BROWSER_ACTIVITY"
    case eventReceiver = "EVENT_RECEIVER"
    case mergeDecision = "MERGE_DECISION"
    case sessionSegment = "SESSION_SEGMENT"
    case storage = "STORAGE"
}

public enum TivraDebugLogLevel: String, Sendable {
    case debug = "DEBUG"
    case info = "INFO"
    case error = "ERROR"
}

public enum TivraDebugLogValue: Sendable, Equatable {
    case string(String)
    case int(Int)
    case int64(Int64)
    case double(Double)
    case bool(Bool)
    case array([TivraDebugLogValue])
    case object([String: TivraDebugLogValue])
    case null
}

extension TivraDebugLogValue: ExpressibleByStringLiteral {
    public init(stringLiteral value: StringLiteralType) {
        self = .string(value)
    }
}

extension TivraDebugLogValue: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: IntegerLiteralType) {
        self = .int(value)
    }
}

extension TivraDebugLogValue: ExpressibleByFloatLiteral {
    public init(floatLiteral value: FloatLiteralType) {
        self = .double(value)
    }
}

extension TivraDebugLogValue: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: BooleanLiteralType) {
        self = .bool(value)
    }
}

extension TivraDebugLogValue: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: TivraDebugLogValue...) {
        self = .array(elements)
    }
}

extension TivraDebugLogValue: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, TivraDebugLogValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }
}

extension TivraDebugLogValue: ExpressibleByNilLiteral {
    public init(nilLiteral: ()) {
        self = .null
    }
}

private extension TivraDebugLogValue {
    var jsonObject: Any {
        switch self {
        case let .string(value):
            return value
        case let .int(value):
            return value
        case let .int64(value):
            return value
        case let .double(value):
            return value
        case let .bool(value):
            return value
        case let .array(values):
            return values.map(\.jsonObject)
        case let .object(values):
            return values.mapValues(\.jsonObject)
        case .null:
            return NSNull()
        }
    }
}

private final class TivraDebugLoggerState: @unchecked Sendable {
    let lock = NSLock()
    var isEnabled: Bool
    var sink: @Sendable (String) -> Void

    init() {
        self.isEnabled = TivraDebugLogger.isEnabled(in: ProcessInfo.processInfo.environment)
        self.sink = { line in
            FileHandle.standardError.write(Data((line + "\n").utf8))
        }
    }
}

public enum TivraDebugLogger {
    private static let state = TivraDebugLoggerState()
    private static let isoFormatter = makeISOFormatter()

    public static var isEnabled: Bool {
        state.lock.lock()
        defer { state.lock.unlock() }
        return state.isEnabled
    }

    public static func reloadConfigurationFromEnvironment() {
        let enabled = isEnabled(in: ProcessInfo.processInfo.environment)
        state.lock.lock()
        defer { state.lock.unlock() }
        state.isEnabled = enabled
    }

    public static func log(
        _ category: TivraDebugLogCategory,
        level: TivraDebugLogLevel = .debug,
        payload: @autoclosure () -> [String: Any] = [:]
    ) {
        let sink: (@Sendable (String) -> Void)?

        state.lock.lock()
        if state.isEnabled {
            sink = state.sink
        } else {
            sink = nil
        }
        state.lock.unlock()

        guard let sink else {
            return
        }

        sink(formatLine(category: category, level: level, date: Date(), payload: payload()))
    }

    static func isEnabled(in environment: [String: String]) -> Bool {
        guard let rawValue = environment["TIVRA_DEBUG_LOGS"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawValue.isEmpty
        else {
            return false
        }

        switch rawValue.lowercased() {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }

    static func formatLine(
        category: TivraDebugLogCategory,
        level: TivraDebugLogLevel,
        date: Date,
        payload: [String: Any]
    ) -> String {
        let timestamp = isoFormatter.string(from: date)
        let payloadJSON = compactJSONString(for: payload)
        return "\(timestamp) \(category.rawValue) \(level.rawValue) \(payloadJSON)"
    }

    static func configureForTesting(enabled: Bool, sink: @escaping @Sendable (String) -> Void) {
        state.lock.lock()
        defer { state.lock.unlock() }
        state.isEnabled = enabled
        state.sink = sink
    }

    static func resetForTesting() {
        state.lock.lock()
        defer { state.lock.unlock() }
        state.isEnabled = isEnabled(in: ProcessInfo.processInfo.environment)
        state.sink = { line in
            FileHandle.standardError.write(Data((line + "\n").utf8))
        }
    }

    private static func compactJSONString(for payload: [String: Any]) -> String {
        let normalized = payload.mapValues(normalizeJSONObjectValue)

        guard JSONSerialization.isValidJSONObject(normalized),
              let data = try? JSONSerialization.data(withJSONObject: normalized, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8)
        else {
            return #"{"payload_encoding_error":true}"#
        }

        return json
    }

    private static func normalizeJSONObjectValue(_ value: Any) -> Any {
        switch value {
        case let value as TivraDebugLogValue:
            return value.jsonObject
        case let value as String:
            return value
        case let value as Int:
            return value
        case let value as Int64:
            return value
        case let value as Double:
            return value
        case let value as Bool:
            return value
        case let value as [Any]:
            return value.map(normalizeJSONObjectValue)
        case let value as [String: Any]:
            return value.mapValues(normalizeJSONObjectValue)
        case is NSNull:
            return NSNull()
        default:
            return String(describing: value)
        }
    }

    private static func makeISOFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }
}
