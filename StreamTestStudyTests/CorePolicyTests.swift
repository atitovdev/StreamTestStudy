//
//  CorePolicyTests.swift
//  StreamTestStudyTests
//
//  Created by a.titov on 17.08.2026.
//

import CoreGraphics
import Foundation
import Testing
@testable import StreamTestStudy

struct CorePolicyTests {
    @Test func reconnectPolicyIsBoundedAndOneBased() {
        let policy = ReconnectPolicy.standard

        #expect(policy.delay(forAttempt: 0) == nil)
        #expect(policy.delay(forAttempt: 1) == .seconds(1))
        #expect(policy.delay(forAttempt: 5) == .seconds(16))
        #expect(policy.delay(forAttempt: 6) == nil)
    }

    @Test func streamProfileSelectsSizeForOrientation() {
        #expect(
            StreamProfile.standard.size(for: .portrait) ==
                VideoSize(width: 720, height: 1280)
        )
        #expect(
            StreamProfile.standard.size(for: .landscapeRight) ==
                VideoSize(width: 1280, height: 720)
        )
    }

    @Test func clockTextUsesTheCurrentWallClock() throws {
        let calendar = Calendar.autoupdatingCurrent
        let date = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 8, day: 15, hour: 9, minute: 7, second: 5))
        )

        #expect(clockText(for: date, calendar: calendar) == "09:07:05")
    }

    @Test @MainActor func clockArtworkUsesStreamPixelsInsteadOfDeviceScreenScale() throws {
        let image = try #require(
            ClockArtworkRenderer.makeImage(
                text: "09:07:05",
                outputSize: StreamProfile.standard.portraitSize
            )
        )

        #expect(image.width < StreamProfile.standard.portraitSize.width / 3)
        #expect(image.height < 100)
    }
}
