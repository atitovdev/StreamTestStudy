//
//  ClockOverlayCoordinator.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

import Foundation

actor ClockOverlayCoordinator {
    private let updateInterval: Duration
    private let clock = ContinuousClock()
    private var updateTask: Task<Void, Never>?

    init(updateInterval: Duration = .seconds(1)) {
        self.updateInterval = updateInterval
    }

    func start(onUpdate: @escaping @Sendable (String) async -> Void) {
        updateTask?.cancel()
        updateTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await onUpdate(clockText(for: Date()))
                do {
                    try await self.clock.sleep(for: self.updateInterval)
                } catch {
                    return
                }
            }
        }
    }

    func stop() {
        updateTask?.cancel()
        updateTask = nil
    }
}

func clockText(for date: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
    let components = calendar.dateComponents([.hour, .minute, .second], from: date)
    return String(
        format: "%02d:%02d:%02d",
        components.hour ?? 0,
        components.minute ?? 0,
        components.second ?? 0
    )
}
