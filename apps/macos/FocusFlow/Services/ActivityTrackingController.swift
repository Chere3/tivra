import Foundation
import Network
import OSLog
import TivraCore

@MainActor
final class ActivityTrackingController {
    private let logger = Logger(subsystem: "com.chere3.focusflow", category: "activity-tracking")
    private let eventRecorder: ActivityEventRecorder
    private let appActivityWatcher: AppActivityWatcher
    private let idleMonitor: IdleMonitor
    private let localhostFallbackReceiver: LocalhostFallbackReceiver
    private var hasStarted = false

    init(databaseManager: DatabaseManager = .shared) {
        let eventRecorder = ActivityEventRecorder(databaseManager: databaseManager)
        self.eventRecorder = eventRecorder
        self.appActivityWatcher = AppActivityWatcher(onEvent: eventRecorder.persist)
        self.idleMonitor = IdleMonitor(onEvent: eventRecorder.persist)
        self.localhostFallbackReceiver = LocalhostFallbackReceiver(databaseManager: databaseManager)
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        logger.debug("Starting activity tracking services")
        localhostFallbackReceiver.start()
        appActivityWatcher.start()
        idleMonitor.start()
    }

    func stop() {
        guard hasStarted else { return }
        hasStarted = false

        localhostFallbackReceiver.stop()
        appActivityWatcher.stop()
        idleMonitor.stop()
    }
}

private final class ActivityEventRecorder {
    private let databaseManager: DatabaseManager
    private let queue = DispatchQueue(label: "com.chere3.focusflow.activity-events", qos: .utility)
    private let logger = Logger(subsystem: "com.chere3.focusflow", category: "activity-recorder")

    init(databaseManager: DatabaseManager) {
        self.databaseManager = databaseManager
    }

    func persist(_ event: TivraEvent) {
        queue.async { [databaseManager, logger] in
            var storedEvent = event

            do {
                try databaseManager.insert(&storedEvent)
            } catch {
                logger.error("Failed to persist activity event \(event.type.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

private final class LocalhostFallbackReceiver {
    private let databaseManager: DatabaseManager
    private let queue = DispatchQueue(label: "com.chere3.focusflow.local-event-receiver", qos: .utility)
    private let hostString = "127.0.0.1"
    private let host = NWEndpoint.Host("127.0.0.1")
    private let port = NWEndpoint.Port(rawValue: 4242)!
    private var listener: NWListener?

    init(databaseManager: DatabaseManager) {
        self.databaseManager = databaseManager
    }

    func start() {
        guard listener == nil else { return }

        do {
            let parameters = NWParameters(tls: nil, tcp: NWProtocolTCP.Options())
            parameters.requiredLocalEndpoint = .hostPort(host: host, port: port)

            let listener = try NWListener(using: parameters)
            listener.stateUpdateHandler = { state in
                TivraDebugLogger.log(
                    .eventReceiver,
                    level: state.logLevel,
                    payload: state.logPayload(host: self.hostString, port: Int(self.port.rawValue))
                )
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }

            self.listener = listener
            listener.start(queue: queue)
        } catch {
            TivraDebugLogger.log(
                .eventReceiver,
                level: .error,
                payload: [
                    "action": "start_failed",
                    "error": error.localizedDescription,
                    "host": hostString,
                    "port": Int(port.rawValue)
                ]
            )
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handle(_ connection: NWConnection) {
        connection.stateUpdateHandler = { state in
            guard case .failed(let error) = state else {
                return
            }

            TivraDebugLogger.log(
                .eventReceiver,
                level: .error,
                payload: [
                    "action": "connection_failed",
                    "error": error.localizedDescription
                ]
            )
        }

        connection.start(queue: queue)
        receiveNextChunk(on: connection, buffer: Data())
    }

    private func receiveNextChunk(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }

            if let error {
                TivraDebugLogger.log(
                    .eventReceiver,
                    level: .error,
                    payload: [
                        "action": "receive_failed",
                        "error": error.localizedDescription
                    ]
                )
                connection.cancel()
                return
            }

            var accumulated = buffer
            if let data, !data.isEmpty {
                accumulated.append(data)
            }

            do {
                if let request = try HTTPRequest.parse(from: accumulated) {
                    self.process(request, on: connection)
                    return
                }

                if isComplete {
                    self.reject(connection, reason: "incomplete_request")
                    return
                }

                self.receiveNextChunk(on: connection, buffer: accumulated)
            } catch {
                self.reject(connection, reason: "request_parse_failed", details: error.localizedDescription)
            }
        }
    }

    private func process(_ request: HTTPRequest, on connection: NWConnection) {
        TivraDebugLogger.log(
            .eventReceiver,
            level: .debug,
            payload: [
                "action": "request_received",
                "body_bytes": request.body.count,
                "method": request.method,
                "path": request.path
            ]
        )

        do {
            var event = try TivraEventReceiver.decodeRequest(
                method: request.method,
                path: request.path,
                body: request.body
            )

            TivraDebugLogger.log(
                .eventReceiver,
                level: .info,
                payload: [
                    "action": "request_accepted",
                    "event_type": event.type.rawValue,
                    "source": event.source.rawValue,
                    "ts": event.ts
                ]
            )

            do {
                try databaseManager.insert(&event)
            } catch {
                TivraDebugLogger.log(
                    .eventReceiver,
                    level: .error,
                    payload: [
                        "action": "persist_failed",
                        "error": error.localizedDescription,
                        "event_type": event.type.rawValue,
                        "source": event.source.rawValue,
                        "ts": event.ts
                    ]
                )
                respond(
                    on: connection,
                    status: .internalServerError,
                    body: #"{"ok":false,"error":"server_error"}"#
                )
                return
            }

            respond(on: connection, status: .ok, body: #"{"ok":true}"#)
        } catch {
            TivraDebugLogger.log(
                .eventReceiver,
                level: .error,
                payload: [
                    "action": "request_rejected",
                    "error": error.localizedDescription,
                    "method": request.method,
                    "path": request.path
                ]
            )
            respond(on: connection, status: .badRequest, body: #"{"ok":false,"error":"bad_request"}"#)
        }
    }

    private func reject(_ connection: NWConnection, reason: String, details: String? = nil) {
        TivraDebugLogger.log(
            .eventReceiver,
            level: .error,
            payload: [
                "action": reason,
                "details": details ?? NSNull()
            ]
        )
        respond(on: connection, status: .badRequest, body: #"{"ok":false,"error":"bad_request"}"#)
    }

    private func respond(on connection: NWConnection, status: HTTPStatus, body: String) {
        let bodyData = Data(body.utf8)
        let response = """
        HTTP/1.1 \(status.code) \(status.reasonPhrase)\r
        Content-Type: application/json\r
        Content-Length: \(bodyData.count)\r
        Connection: close\r
        \r
        \(body)
        """

        connection.send(content: Data(response.utf8), completion: .contentProcessed { sendError in
            if let sendError {
                TivraDebugLogger.log(
                    .eventReceiver,
                    level: .error,
                    payload: [
                        "action": "response_failed",
                        "error": sendError.localizedDescription,
                        "status": status.code
                    ]
                )
            }
            connection.cancel()
        })
    }
}

private struct HTTPRequest {
    let method: String
    let path: String
    let body: Data

    static func parse(from data: Data) throws -> HTTPRequest? {
        let delimiter = Data("\r\n\r\n".utf8)
        guard let headerRange = data.range(of: delimiter) else {
            return nil
        }

        let headerData = data[..<headerRange.lowerBound]
        guard let headerString = String(data: headerData, encoding: .utf8) else {
            throw HTTPRequestParseError.invalidHeaders
        }

        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            throw HTTPRequestParseError.invalidRequestLine
        }

        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else {
            throw HTTPRequestParseError.invalidRequestLine
        }

        let headers = try parseHeaders(Array(lines.dropFirst()))
        let contentLength = headers["content-length"].flatMap(Int.init) ?? 0
        let bodyStartIndex = headerRange.upperBound
        let availableBodyBytes = data.count - bodyStartIndex

        guard availableBodyBytes >= contentLength else {
            return nil
        }

        let body = data.subdata(in: bodyStartIndex..<(bodyStartIndex + contentLength))
        return HTTPRequest(method: String(parts[0]), path: String(parts[1]), body: body)
    }

    private static func parseHeaders(_ lines: [String]) throws -> [String: String] {
        var headers: [String: String] = [:]

        for line in lines where !line.isEmpty {
            let components = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard components.count == 2 else {
                throw HTTPRequestParseError.invalidHeaders
            }

            let name = components[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = components[1].trimmingCharacters(in: .whitespacesAndNewlines)
            headers[name] = value
        }

        return headers
    }
}

private enum HTTPRequestParseError: Error {
    case invalidRequestLine
    case invalidHeaders
}

private enum HTTPStatus {
    case ok
    case badRequest
    case internalServerError

    var code: Int {
        switch self {
        case .ok:
            return 200
        case .badRequest:
            return 400
        case .internalServerError:
            return 500
        }
    }

    var reasonPhrase: String {
        switch self {
        case .ok:
            return "OK"
        case .badRequest:
            return "Bad Request"
        case .internalServerError:
            return "Internal Server Error"
        }
    }
}

private extension NWListener.State {
    var logLevel: TivraDebugLogLevel {
        switch self {
        case .failed:
            return .error
        case .ready:
            return .info
        default:
            return .debug
        }
    }

    func logPayload(host: String, port: Int) -> [String: Any] {
        switch self {
        case .cancelled:
            return [
                "action": "listener_cancelled",
                "host": host,
                "port": port
            ]
        case .failed(let error):
            return [
                "action": "listener_failed",
                "error": error.localizedDescription,
                "host": host,
                "port": port
            ]
        case .ready:
            return [
                "action": "listener_ready",
                "host": host,
                "port": port
            ]
        case .setup:
            return [
                "action": "listener_setup",
                "host": host,
                "port": port
            ]
        case .waiting(let error):
            return [
                "action": "listener_waiting",
                "error": error.localizedDescription,
                "host": host,
                "port": port
            ]
        @unknown default:
            return [
                "action": "listener_unknown_state",
                "host": host,
                "port": port
            ]
        }
    }
}
