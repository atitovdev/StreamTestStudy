//
//  StreamConfigurationValidator.swift
//  StreamTestStudy
//
//  Created by a.titov on 15.08.2026.
//

import Foundation

enum ConfigurationField: Hashable {
    case endpoint
    case streamKey
}

struct StreamConfigurationValidation {
    let destination: StreamDestination?
    let errors: [ConfigurationField: String]
}

enum StreamConfigurationValidator {
    static func validate(endpoint: String, streamKey: String) -> StreamConfigurationValidation {
        let endpointString = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = streamKey.trimmingCharacters(in: .whitespacesAndNewlines)
        var errors: [ConfigurationField: String] = [:]

        let endpoint = URL(string: endpointString)
        if endpointString.isEmpty {
            errors[.endpoint] = "Stream URL is required."
        } else if let endpoint, let scheme = endpoint.scheme?.lowercased(), !["rtmp", "rtmps"].contains(scheme) {
            errors[.endpoint] = "Use an RTMP or RTMPS URL."
        } else if endpoint?.host == nil {
            errors[.endpoint] = "Enter a complete streaming server URL."
        }

        if key.isEmpty {
            errors[.streamKey] = "Stream key is required."
        } else if key.contains(where: { $0.isWhitespace }) {
            errors[.streamKey] = "Stream key cannot contain spaces."
        }

        guard errors.isEmpty, let endpoint else {
            return StreamConfigurationValidation(destination: nil, errors: errors)
        }

        return StreamConfigurationValidation(
            destination: StreamDestination(endpoint: endpoint, streamKey: StreamKey(key)),
            errors: [:]
        )
    }
}
