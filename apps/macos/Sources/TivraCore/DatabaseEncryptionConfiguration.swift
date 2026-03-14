import Foundation

public enum DatabaseEncryptionMode: String {
    case disabled
    case prepared
    case sqlCipher
}

public struct DatabaseEncryptionConfiguration {
    public let mode: DatabaseEncryptionMode
    public let keyProvider: (() throws -> String?)?

    public init(
        mode: DatabaseEncryptionMode = .disabled,
        keyProvider: (() throws -> String?)? = nil
    ) {
        self.mode = mode
        self.keyProvider = keyProvider
    }
}

public enum DatabaseEncryptionSettings {
    private static let queue = DispatchQueue(label: "com.chere3.focusflow.database-encryption-settings")
    private static var configuration = DatabaseEncryptionConfiguration()

    public static func configure(_ configuration: DatabaseEncryptionConfiguration) {
        queue.sync {
            self.configuration = configuration
        }
    }

    static func current() -> DatabaseEncryptionConfiguration {
        queue.sync { configuration }
    }
}
