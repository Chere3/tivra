import CoreFoundation
import Foundation

public enum TivraEventReceiverError: Error, Equatable {
    case invalidMethod(String)
    case invalidPath(String)
    case invalidJSON
    case missingField(String)
    case invalidField(String)
    case unknownEventType(String)
    case unknownSource(String)
    case invalidPayload(TivraEventType)
}

extension TivraEventReceiverError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .invalidMethod(method):
            return "Unsupported HTTP method: \(method)"
        case let .invalidPath(path):
            return "Unsupported HTTP path: \(path)"
        case .invalidJSON:
            return "Request body must be a JSON object"
        case let .missingField(field):
            return "Missing required field: \(field)"
        case let .invalidField(field):
            return "Invalid field: \(field)"
        case let .unknownEventType(type):
            return "Unknown event type: \(type)"
        case let .unknownSource(source):
            return "Unknown event source: \(source)"
        case let .invalidPayload(type):
            return "Payload does not match event type: \(type.rawValue)"
        }
    }
}

public enum TivraEventReceiver {
    public static let eventsPath = "/events"

    public static func decodeRequest(method: String, path: String, body: Data) throws -> TivraEvent {
        guard method.uppercased() == "POST" else {
            throw TivraEventReceiverError.invalidMethod(method)
        }

        guard path == eventsPath else {
            throw TivraEventReceiverError.invalidPath(path)
        }

        guard
            let object = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            throw TivraEventReceiverError.invalidJSON
        }

        let type = try decodeEventType(from: object["type"])
        let ts = try decodeTimestamp(from: object["ts"])
        let source = try decodeSource(from: object["source"])

        guard let payloadObject = object["payload"] as? [String: Any] else {
            if object["payload"] == nil {
                throw TivraEventReceiverError.missingField("payload")
            }

            throw TivraEventReceiverError.invalidField("payload")
        }

        let payload = try JSONSerialization.data(withJSONObject: payloadObject, options: [.sortedKeys])
        try validatePayload(payload, for: type)

        return TivraEvent(type: type, ts: ts, source: source, payload: payload)
    }

    private static func decodeEventType(from rawValue: Any?) throws -> TivraEventType {
        guard let rawValue else {
            throw TivraEventReceiverError.missingField("type")
        }

        guard let stringValue = rawValue as? String else {
            throw TivraEventReceiverError.invalidField("type")
        }

        guard let eventType = TivraEventType(rawValue: stringValue) else {
            throw TivraEventReceiverError.unknownEventType(stringValue)
        }

        return eventType
    }

    private static func decodeTimestamp(from rawValue: Any?) throws -> Int64 {
        guard let rawValue else {
            throw TivraEventReceiverError.missingField("ts")
        }

        guard let number = rawValue as? NSNumber else {
            throw TivraEventReceiverError.invalidField("ts")
        }

        guard CFGetTypeID(number) != CFBooleanGetTypeID() else {
            throw TivraEventReceiverError.invalidField("ts")
        }

        let timestamp = number.int64Value
        guard Double(timestamp) == number.doubleValue else {
            throw TivraEventReceiverError.invalidField("ts")
        }

        return timestamp
    }

    private static func decodeSource(from rawValue: Any?) throws -> TivraEventSource {
        guard let rawValue else {
            throw TivraEventReceiverError.missingField("source")
        }

        guard let stringValue = rawValue as? String else {
            throw TivraEventReceiverError.invalidField("source")
        }

        guard let source = TivraEventSource(rawValue: stringValue) else {
            throw TivraEventReceiverError.unknownSource(stringValue)
        }

        return source
    }

    private static func validatePayload(_ payload: Data, for type: TivraEventType) throws {
        let decoder = JSONDecoder()

        do {
            switch type {
            case .appActive:
                _ = try decoder.decode(AppActivityPayload.self, from: payload)
            case .tabActive, .tabBlur, .windowBlur:
                _ = try decoder.decode(TabPayload.self, from: payload)
            case .idleStart, .idleEnd:
                _ = try decoder.decode(IdlePayload.self, from: payload)
            case .heartbeat:
                _ = try decoder.decode(HeartbeatPayload.self, from: payload)
            }
        } catch {
            throw TivraEventReceiverError.invalidPayload(type)
        }
    }
}
