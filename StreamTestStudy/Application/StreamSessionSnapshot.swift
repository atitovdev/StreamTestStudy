//
//  StreamSessionSnapshot.swift
//  StreamTestStudy
//
//  Created by a.titov on 15.08.2026.
//

import Foundation

struct StreamSessionSnapshot: Sendable {
    let phase: StreamSessionPhase
    let cameraCapabilities: CameraCapabilities?
    let microphoneState: MicrophoneState
    let orientation: VideoOrientation
    let duration: Duration
    let endpoint: URL
    let profile: StreamProfile
    let engineMetrics: EngineMetrics?
    let reconnectAttempt: Int
    let failure: StreamFailure?
    let clockText: String?

    var broadcastStatus: BroadcastStatus {
        phase.broadcastStatus
    }
}
