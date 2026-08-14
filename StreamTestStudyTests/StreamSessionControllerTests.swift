//
//  StreamSessionControllerTests.swift
//  StreamTestStudyTests
//
//  Created by a.titov on 17.08.2026.
//

import Foundation
import Testing
@testable import StreamTestStudy

struct StreamSessionControllerTests {
    @Test func stoppingAndRestartingBroadcastKeepsPreviewAndClockAlive() async throws {
        let engine = TestStreamingEngine()
        let controller = makeController(engine: engine)
        let recorder = SnapshotRecorder()
        let snapshotTask = await recordSnapshots(from: controller, in: recorder)
        defer { snapshotTask.cancel() }

        await controller.send(.startPreview)
        try await waitUntil { await recorder.phase == .previewing }

        await controller.send(.startStream)
        try await waitUntil { await recorder.phase == .online }
        #expect(await engine.publishingConfigurations.count == 1)

        await controller.send(.stopStream)
        try await waitUntil { await recorder.phase == .previewing }
        let clockUpdateCountAfterStop = await engine.clockUpdateCount
        try await waitUntil { await engine.clockUpdateCount > clockUpdateCountAfterStop }
        #expect(await engine.stopPreviewCount == 0)

        await controller.send(.startStream)
        try await waitUntil {
            let phase = await recorder.phase
            let publishingCount = await engine.publishingConfigurations.count
            return phase == .online && publishingCount == 2
        }
        let clockUpdateCountAfterRestart = await engine.clockUpdateCount
        try await waitUntil { await engine.clockUpdateCount > clockUpdateCountAfterRestart }
        #expect(await engine.startPreviewCount == 1)
        #expect(await engine.stopPreviewCount == 0)

        await controller.shutdown()
    }

    @Test func staleDisconnectFromPreviousBroadcastIsIgnored() async throws {
        let engine = TestStreamingEngine()
        let controller = makeController(engine: engine)
        let recorder = SnapshotRecorder()
        let snapshotTask = await recordSnapshots(from: controller, in: recorder)
        defer { snapshotTask.cancel() }

        await controller.send(.startPreview)
        try await waitUntil { await recorder.phase == .previewing }
        await controller.send(.startStream)
        try await waitUntil { await recorder.phase == .online }
        let firstIdentity = try #require(await engine.publishingConfigurations.first?.connectionIdentity)

        await controller.send(.stopStream)
        try await waitUntil { await recorder.phase == .previewing }
        await controller.send(.startStream)
        try await waitUntil {
            let phase = await recorder.phase
            let publishingCount = await engine.publishingConfigurations.count
            return phase == .online && publishingCount == 2
        }
        let secondIdentity = try #require(await engine.publishingConfigurations.last?.connectionIdentity)
        #expect(firstIdentity != secondIdentity)

        await engine.emitDisconnect(firstIdentity)
        try await Task.sleep(for: .milliseconds(50))
        #expect(await recorder.phase == .online)
        #expect(await engine.publishingConfigurations.count == 2)

        await controller.shutdown()
    }

    @Test func terminalPublishingFailureReturnsToTheExistingPreview() async throws {
        let engine = TestStreamingEngine()
        await engine.failNextPublishingAttempt(with: .authenticationRejected)
        let controller = makeController(engine: engine)
        let recorder = SnapshotRecorder()
        let snapshotTask = await recordSnapshots(from: controller, in: recorder)
        defer { snapshotTask.cancel() }

        await controller.send(.startPreview)
        try await waitUntil { await recorder.phase == .previewing }
        await controller.send(.startStream)
        try await waitUntil {
            let phase = await recorder.phase
            let failure = await recorder.failure
            return phase == .previewing && failure == .authenticationRejected
        }

        #expect(await engine.stopPublishingCount == 1)
        #expect(await engine.stopPreviewCount == 0)

        await controller.shutdown()
    }

    private func makeController(engine: TestStreamingEngine) -> StreamSessionController {
        StreamSessionController(
            destination: StreamDestination(
                endpoint: URL(string: "rtmps://example.com/app")!,
                streamKey: StreamKey("test-key")
            ),
            permissionService: TestPermissionService(),
            engineFactory: TestStreamingEngineFactory(engine: engine),
            idleTimerController: TestIdleTimerController(),
            clockOverlayCoordinator: ClockOverlayCoordinator(updateInterval: .milliseconds(10))
        )
    }

    private func recordSnapshots(
        from controller: StreamSessionController,
        in recorder: SnapshotRecorder
    ) async -> Task<Void, Never> {
        let snapshots = await controller.snapshots()
        return Task {
            for await snapshot in snapshots {
                await recorder.record(snapshot)
            }
        }
    }

    private func waitUntil(
        timeout: Duration = .seconds(2),
        condition: @escaping @Sendable () async -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            if await condition() { return }
            try await clock.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting for an asynchronous stream condition")
    }
}

private struct TestPermissionService: MediaPermissionService {
    func cameraStatus() -> MediaPermissionStatus { .authorized }
    func requestCameraAccess() async -> MediaPermissionStatus { .authorized }
    func microphoneStatus() -> MediaPermissionStatus { .authorized }
    func requestMicrophoneAccess() async -> MediaPermissionStatus { .authorized }
}

private struct TestStreamingEngineFactory: StreamingEngineFactory {
    let engine: TestStreamingEngine

    func makeEngine() async throws -> any StreamingEngine {
        engine
    }
}

private actor TestIdleTimerController: IdleTimerControlling {
    private(set) var isDisabled = false

    func setIdleTimerDisabled(_ isDisabled: Bool) {
        self.isDisabled = isDisabled
    }
}

private actor SnapshotRecorder {
    private var latest: StreamSessionSnapshot?

    var phase: StreamSessionPhase { latest?.phase ?? .idle(.initial) }
    var failure: StreamFailure? { latest?.failure }

    func record(_ snapshot: StreamSessionSnapshot) {
        latest = snapshot
    }
}

private actor TestStreamingEngine: StreamingEngine {
    private(set) var startPreviewCount = 0
    private(set) var stopPreviewCount = 0
    private(set) var stopPublishingCount = 0
    private(set) var clockUpdateCount = 0
    private(set) var publishingConfigurations: [ActiveStreamConfiguration] = []
    private var nextPublishingFailure: StreamFailure?
    private let disconnectionEvents: AsyncStream<BroadcastConnectionIdentity>
    private let disconnectionContinuation: AsyncStream<BroadcastConnectionIdentity>.Continuation

    init() {
        let events = AsyncStream<BroadcastConnectionIdentity>.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
        disconnectionEvents = events.stream
        disconnectionContinuation = events.continuation
    }

    func startPreview(
        profile: StreamProfile,
        orientation: VideoOrientation
    ) async throws -> CameraCapabilities {
        startPreviewCount += 1
        return CameraCapabilities(availablePositions: [.back, .front], activePosition: .back)
    }

    func startPublishing(
        configuration: ActiveStreamConfiguration,
        audioInput: AudioInputMode
    ) async throws -> AudioInputMode {
        publishingConfigurations.append(configuration)
        if let failure = nextPublishingFailure {
            nextPublishingFailure = nil
            throw failure
        }
        return audioInput
    }

    func stopPublishing() async {
        stopPublishingCount += 1
    }

    func stopPreview() async {
        stopPreviewCount += 1
    }

    func switchCamera(to position: CameraPosition) async throws {}
    func setMicrophoneMuted(_ isMuted: Bool) async throws {}

    func reconfigureVideo(geometry: OutputGeometry) async throws -> VideoReconfigurationResult {
        .applied
    }

    func applyClockOverlay(_ text: String?) async {
        clockUpdateCount += 1
    }

    func currentMetrics() async -> EngineMetrics {
        EngineMetrics(actualFPS: 30, outgoingBitrate: StreamProfile.standard.videoBitrate)
    }

    func disconnections() async -> AsyncStream<BroadcastConnectionIdentity> {
        disconnectionEvents
    }

    func emitDisconnect(_ identity: BroadcastConnectionIdentity) {
        disconnectionContinuation.yield(identity)
    }

    func failNextPublishingAttempt(with failure: StreamFailure) {
        nextPublishingFailure = failure
    }
}
