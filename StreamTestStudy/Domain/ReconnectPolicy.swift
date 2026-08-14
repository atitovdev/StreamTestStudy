//
//  ReconnectPolicy.swift
//  StreamTestStudy
//
//  Created by a.titov on 15.08.2026.
//

import Foundation

struct ReconnectPolicy: Sendable {
    let delays: [Duration]

    static let standard = ReconnectPolicy(delays: [
        .seconds(1),
        .seconds(2),
        .seconds(4),
        .seconds(8),
        .seconds(16)
    ])

    func delay(forAttempt attempt: Int) -> Duration? {
        guard attempt > 0, attempt <= delays.count else { return nil }
        return delays[attempt - 1]
    }
}
