//
//  StreamConfigurationValidatorTests.swift
//  StreamTestStudyTests
//
//  Created by a.titov on 17.08.2026.
//

import Foundation
import Testing
@testable import StreamTestStudy

struct StreamConfigurationValidatorTests {
    @Test func acceptsRTMPDestinationAndTrimsInput() throws {
        let result = StreamConfigurationValidator.validate(
            endpoint: "  rtmp://live.twitch.tv/app/  ",
            streamKey: "  live_123  "
        )

        let destination = try #require(result.destination)
        #expect(result.errors.isEmpty)
        #expect(destination.endpoint.absoluteString == "rtmp://live.twitch.tv/app/")
        let key = destination.streamKey.use { $0 }
        #expect(key == "live_123")
    }

    @Test func rejectsUnsupportedSchemeAndWhitespaceInKey() {
        let result = StreamConfigurationValidator.validate(
            endpoint: "https://example.com/live",
            streamKey: "bad key"
        )

        #expect(result.destination == nil)
        #expect(result.errors[.endpoint] == "Use an RTMP or RTMPS URL.")
        #expect(result.errors[.streamKey] == "Stream key cannot contain spaces.")
    }

    @Test func publishingURLJoinsEndpointAndSecretWithoutChangingStorage() throws {
        let destination = StreamDestination(
            endpoint: try #require(URL(string: "rtmps://example.com/app/")),
            streamKey: StreamKey("secret")
        )

        #expect(try destination.publishingURL().absoluteString == "rtmps://example.com/app/secret")
        #expect(destination.streamKey.description == "[REDACTED]")
    }
}
