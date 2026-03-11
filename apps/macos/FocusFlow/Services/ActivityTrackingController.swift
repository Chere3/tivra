import Foundation
import Network
import OSLog
import Security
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
    private let secretStore: AppKeychainSecretStore
    private let queue = DispatchQueue(label: "com.chere3.focusflow.local-event-receiver", qos: .utility)
    private let hostString = "127.0.0.1"
    private let host = NWEndpoint.Host("127.0.0.1")
    private let port = NWEndpoint.Port(rawValue: 4242)!
    private let nonceCache = InMemoryLocalhostNonceCache(ttl: 120)
    private let authConfiguration = LocalhostRequestAuthenticationConfiguration(timestampTolerance: 60)
    private let bootstrapLifetime: TimeInterval = 60
    private let bootstrapEnabled: Bool
    private let bootstrapDeadline: Date?
    private var bootstrapServed = false
    private var listener: NWListener?

    init(databaseManager: DatabaseManager, secretStore: AppKeychainSecretStore = .shared) {
        self.databaseManager = databaseManager
        self.secretStore = secretStore
        self.bootstrapEnabled = ProcessInfo.processInfo.flagEnabled("TIVRA_ENABLE_LOCALHOST_BOOTSTRAP")
        self.bootstrapDeadline = bootstrapEnabled
            ? Date().addingTimeInterval(bootstrapLifetime)
            : nil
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

        if request.method.uppercased() == "GET", request.path == "/auth/bootstrap" {
            processBootstrap(request, on: connection)
            return
        }

        do {
            let localhostSecret = try secretStore.localhostSigningSecret()
            try LocalhostRequestAuthenticator.authenticate(
                method: request.method,
                path: request.path,
                headers: request.headers,
                body: request.body,
                secret: localhostSecret,
                nonceCache: nonceCache,
                configuration: authConfiguration
            )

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
        } catch let error as LocalhostRequestAuthenticationError {
            let status = httpStatus(for: error)
            TivraDebugLogger.log(
                .eventReceiver,
                level: .error,
                payload: [
                    "action": "request_rejected",
                    "error": error.localizedDescription,
                    "http_status": status.code,
                    "method": request.method,
                    "path": request.path
                ]
            )
            respond(on: connection, status: status, body: errorBody(for: error))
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

    private func processBootstrap(_ request: HTTPRequest, on connection: NWConnection) {
        guard request.method.uppercased() == "GET" else {
            respond(on: connection, status: .badRequest, body: #"{"ok":false,"error":"bad_request"}"#)
            return
        }

        guard bootstrapEnabled else {
            respond(on: connection, status: .forbidden, body: #"{"ok":false,"error":"bootstrap_disabled"}"#)
            return
        }

        guard bootstrapServed == false else {
            respond(on: connection, status: .forbidden, body: #"{"ok":false,"error":"bootstrap_unavailable"}"#)
            return
        }

        if let bootstrapDeadline, Date() > bootstrapDeadline {
            respond(on: connection, status: .forbidden, body: #"{"ok":false,"error":"bootstrap_expired"}"#)
            return
        }

        do {
            let secret = try secretStore.localhostSigningSecret()
            let expiresAt = Int((bootstrapDeadline ?? Date()).timeIntervalSince1970)
            bootstrapServed = true
            respond(
                on: connection,
                status: .ok,
                body: #"{"ok":true,"secret":"\#(secret)","expiresAt":\#(expiresAt)}"#
            )
        } catch {
            respond(on: connection, status: .internalServerError, body: #"{"ok":false,"error":"server_error"}"#)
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

    private func httpStatus(for error: LocalhostRequestAuthenticationError) -> HTTPStatus {
        switch error {
        case .missingHeader, .invalidSignature:
            return .unauthorized
        case .invalidTimestamp, .timestampOutOfRange, .nonceReplay:
            return .forbidden
        }
    }

    private func errorBody(for error: LocalhostRequestAuthenticationError) -> String {
        let code: String

        switch error {
        case .missingHeader, .invalidSignature:
            code = "unauthorized"
        case .invalidTimestamp, .timestampOutOfRange:
            code = "stale_request"
        case .nonceReplay:
            code = "replay_detected"
        }

        return #"{"ok":false,"error":"\#(code)"}"#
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
    let headers: [String: String]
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
        return HTTPRequest(
            method: String(parts[0]),
            path: String(parts[1]),
            headers: headers,
            body: body
        )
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
    case unauthorized
    case forbidden
    case internalServerError

    var code: Int {
        switch self {
        case .ok:
            return 200
        case .badRequest:
            return 400
        case .unauthorized:
            return 401
        case .forbidden:
            return 403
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
        case .unauthorized:
            return "Unauthorized"
        case .forbidden:
            return "Forbidden"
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

final class AppKeychainSecretStore {
    static let shared = AppKeychainSecretStore()

    private let service = "com.chere3.focusflow"
    private let localhostAccount = "localhost-signing-secret"
    private let databaseAccount = "database-encryption-key"

    func localhostSigningSecret() throws -> String {
        try value(for: localhostAccount)
    }

    func databaseEncryptionKey() throws -> String {
        try value(for: databaseAccount)
    }

    private func value(for account: String) throws -> String {
        if let existing = try load(account: account) {
            return existing
        }

        let generated = try generateSecret()
        try save(generated, account: account)
        return generated
    }

    private func generateSecret() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw AppKeychainSecretStoreError.randomGenerationFailed(status)
        }

        return Data(bytes).base64EncodedString()
    }

    private func load(account: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        switch status {
        case errSecSuccess:
            guard
                let data = item as? Data,
                let value = String(data: data, encoding: .utf8)
            else {
                throw AppKeychainSecretStoreError.invalidStoredValue
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            throw AppKeychainSecretStoreError.keychainReadFailed(status)
        }
    }

    private func save(_ value: String, account: String) throws {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        guard updateStatus == errSecItemNotFound else {
            throw AppKeychainSecretStoreError.keychainWriteFailed(updateStatus)
        }

        var createQuery = query
        createQuery[kSecValueData as String] = data

        let createStatus = SecItemAdd(createQuery as CFDictionary, nil)
        guard createStatus == errSecSuccess else {
            throw AppKeychainSecretStoreError.keychainWriteFailed(createStatus)
        }
    }
}

enum AppKeychainSecretStoreError: Error {
    case invalidStoredValue
    case keychainReadFailed(OSStatus)
    case keychainWriteFailed(OSStatus)
    case randomGenerationFailed(OSStatus)
}

extension ProcessInfo {
    func flagEnabled(_ name: String) -> Bool {
        guard let rawValue = environment[name]?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }

        switch rawValue.lowercased() {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }
}
