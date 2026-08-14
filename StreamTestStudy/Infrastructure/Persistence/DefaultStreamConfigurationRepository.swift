//
//  DefaultStreamConfigurationRepository.swift
//  StreamTestStudy
//
//  Created by a.titov on 15.08.2026.
//

import Foundation
import Security

actor DefaultStreamConfigurationRepository: StreamConfigurationRepository {
    private enum Constants {
        static let endpointKey = "stream.endpoint"
        static let keychainService = "com.atitov.StreamTestStudy.stream"
        static let keychainAccount = "stream-key"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() async throws -> StreamDestination? {
        guard let endpointString = defaults.string(forKey: Constants.endpointKey),
              let endpoint = URL(string: endpointString),
              let key = try loadStreamKey() else {
            return nil
        }
        return StreamDestination(endpoint: endpoint, streamKey: StreamKey(key))
    }

    func save(_ destination: StreamDestination) async throws {
        try destination.streamKey.use { key in
            try saveStreamKey(key)
        }
        defaults.set(destination.endpoint.absoluteString, forKey: Constants.endpointKey)
    }

    private func loadStreamKey() throws -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            throw RepositoryError.keychain(status)
        }
        return value
    }

    private func saveStreamKey(_ value: String) throws {
        let data = Data(value.utf8)
        let query = baseQuery()
        let updateStatus = SecItemUpdate(
            query as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw RepositoryError.keychain(updateStatus)
        }

        var insertion = query
        insertion[kSecValueData as String] = data
        let addStatus = SecItemAdd(insertion as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw RepositoryError.keychain(addStatus)
        }
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Constants.keychainService,
            kSecAttrAccount as String: Constants.keychainAccount,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
    }
}

private enum RepositoryError: Error {
    case keychain(OSStatus)
}
