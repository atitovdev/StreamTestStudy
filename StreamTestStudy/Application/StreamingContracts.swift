//
//  StreamingContracts.swift
//  StreamTestStudy
//
//  Created by a.titov on 15.08.2026.
//

import Foundation

enum MediaPermissionStatus: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

protocol MediaPermissionService: Sendable {
    func cameraStatus() -> MediaPermissionStatus
    func requestCameraAccess() async -> MediaPermissionStatus
    func microphoneStatus() -> MediaPermissionStatus
    func requestMicrophoneAccess() async -> MediaPermissionStatus
}

protocol StreamConfigurationRepository: Sendable {
    func load() async throws -> StreamDestination?
    func save(_ destination: StreamDestination) async throws
}

protocol StreamingEngineFactory: Sendable {
    func makeEngine() async throws -> any StreamingEngine
}

enum VideoReconfigurationResult: Equatable, Sendable {
    case applied
    case requiresReconnect
}

struct EngineMetrics: Sendable {
    let actualFPS: Int?
    let outgoingBitrate: Int?
}

protocol StreamingEngine: Sendable {
    func startPreview(
        profile: StreamProfile,
        orientation: VideoOrientation
    ) async throws -> CameraCapabilities

    func validatePublishingConfiguration(
        profile: StreamProfile,
        orientation: VideoOrientation
    ) async -> StreamValidationResult

    func startPublishing(
        configuration: ActiveStreamConfiguration,
        audioInput: AudioInputMode
    ) async throws -> AudioInputMode

    func stopPublishing() async
    func stopPreview() async
    func switchCamera(to position: CameraPosition) async throws
    func setMicrophoneMuted(_ isMuted: Bool) async throws
    func reconfigureVideo(geometry: OutputGeometry) async throws -> VideoReconfigurationResult
    func applyClockOverlay(_ text: String?) async
    func currentMetrics() async -> EngineMetrics
    func disconnections() async -> AsyncStream<BroadcastConnectionIdentity>
}

extension StreamingEngine {
    func validatePublishingConfiguration(
        profile: StreamProfile,
        orientation: VideoOrientation
    ) async -> StreamValidationResult {
        .valid
    }
}

protocol IdleTimerControlling: Sendable {
    func setIdleTimerDisabled(_ isDisabled: Bool) async
}
