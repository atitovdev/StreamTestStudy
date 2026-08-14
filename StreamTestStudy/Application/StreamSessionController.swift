//
//  StreamSessionController.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

import Foundation

actor StreamSessionController {
    private struct PreviewRuntime {
        let id: PreviewSessionID
        let engine: any StreamingEngine
        var operationTask: Task<Void, Never>?
        var eventTask: Task<Void, Never>?
    }

    private struct BroadcastRuntime {
        let id: BroadcastSessionID
        var attemptID: ConnectionAttemptID?
        var startedAt: ContinuousClock.Instant?
        var operationTask: Task<Void, Never>?
        var reconnectTask: Task<Void, Never>?
        var metricsTask: Task<Void, Never>?
    }

    private let destination: StreamDestination
    private let profile: StreamProfile
    private let permissionService: any MediaPermissionService
    private let engineFactory: any StreamingEngineFactory
    private let idleTimerController: any IdleTimerControlling
    private let clockOverlayCoordinator: ClockOverlayCoordinator
    private let clock = ContinuousClock()

    private var machine: StreamSessionStateMachine
    private var pendingPreviewID: PreviewSessionID?
    private var pendingPreviewTask: Task<Void, Never>?
    private var previewRuntime: PreviewRuntime?
    private var broadcastRuntime: BroadcastRuntime?
    private var broadcastTeardownID: UUID?
    private var broadcastTeardownTask: Task<Void, Never>?
    private var previewTeardownID: UUID?
    private var previewTeardownTask: Task<Void, Never>?
    private var engineMetrics = EngineMetrics(actualFPS: nil, outgoingBitrate: nil)
    private var clockText: String?
    private var transientFailure: StreamFailure?
    private var subscribers: [UUID: AsyncStream<StreamSessionSnapshot>.Continuation] = [:]

    init(
        destination: StreamDestination,
        profile: StreamProfile = .standard,
        permissionService: any MediaPermissionService,
        engineFactory: any StreamingEngineFactory,
        idleTimerController: any IdleTimerControlling,
        clockOverlayCoordinator: ClockOverlayCoordinator = ClockOverlayCoordinator()
    ) {
        self.destination = destination
        self.profile = profile
        self.permissionService = permissionService
        self.engineFactory = engineFactory
        self.idleTimerController = idleTimerController
        self.clockOverlayCoordinator = clockOverlayCoordinator
        machine = StreamSessionStateMachine(profile: profile)
    }

    func snapshots() -> AsyncStream<StreamSessionSnapshot> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<StreamSessionSnapshot>.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
        subscribers[id] = continuation
        continuation.yield(makeSnapshot())
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            Task { await self.removeSubscriber(id) }
        }
        return stream
    }

    func send(_ event: StreamSessionEvent) {
        let previousState = machine.state
        let commands = machine.handle(event)
        guard previousState != machine.state || !commands.isEmpty else { return }

        prepareForAcceptedEvent(commands)
        synchronizeRuntime(previousPhase: previousState.phase, currentPhase: machine.state.phase)
        publishSnapshot()
        execute(commands)
    }

    func shutdown() async {
        transientFailure = nil

        let pendingTask = retirePendingPreview()
        let preview = retirePreviewRuntime()
        let broadcast = retireBroadcastRuntime()
        let existingBroadcastTeardown = broadcastTeardownTask
        let existingPreviewTeardown = previewTeardownTask
        broadcastTeardownID = nil
        existingBroadcastTeardown?.cancel()
        broadcastTeardownTask = nil
        previewTeardownID = nil
        existingPreviewTeardown?.cancel()
        previewTeardownTask = nil

        await clockOverlayCoordinator.stop()
        await broadcast?.operationTask?.value
        await pendingTask?.value
        await preview?.operationTask?.value
        await existingBroadcastTeardown?.value
        await existingPreviewTeardown?.value
        await preview?.engine.stopPreview()
        await idleTimerController.setIdleTimerDisabled(false)
    }

    private func prepareForAcceptedEvent(_ commands: [StreamCommand]) {
        if commands.contains(where: { if case .requestCameraPermission = $0 { true } else { false } }) {
            transientFailure = nil
            pendingPreviewTask?.cancel()
            pendingPreviewID = PreviewSessionID()
        }

        if commands.contains(where: { if case .requestMicrophonePermission = $0 { true } else { false } }) {
            transientFailure = nil
            _ = retireBroadcastRuntime()
            broadcastRuntime = BroadcastRuntime(id: BroadcastSessionID())
            engineMetrics = EngineMetrics(actualFPS: nil, outgoingBitrate: nil)
        }
    }

    private func execute(_ commands: [StreamCommand]) {
        for command in commands {
            switch command {
            case .requestCameraPermission:
                startCameraPermissionRequest()
            case .startPreview:
                startPreviewPreparation()
            case .validatePublishingConfiguration:
                validatePublishingConfiguration()
            case .requestMicrophonePermission:
                startMicrophonePermissionRequest()
            case .startPublishing(let audioMode):
                startPublishing(audioMode: audioMode)
            case .stopPublishing:
                beginBroadcastTeardown()
            case .stopEverything:
                beginPreviewTeardown()
            case .switchCamera(let position):
                switchCamera(to: position)
            case .setMicrophoneMuted(let isMuted):
                setMicrophoneMuted(isMuted)
            case .reconfigureVideo(let geometry):
                reconfigureVideo(geometry)
            case .scheduleReconnect(let attempt, let delay):
                scheduleReconnect(attempt: attempt, delay: delay)
            }
        }
    }

    private func startCameraPermissionRequest() {
        guard let previewID = pendingPreviewID else { return }
        pendingPreviewTask?.cancel()
        let task = Task { [weak self] in
            guard let self else { return }
            let current = self.permissionService.cameraStatus()
            let status = current == .notDetermined
                ? await self.permissionService.requestCameraAccess()
                : current
            guard await self.isPendingPreview(previewID) else { return }
            await self.send(.cameraPermissionResolved(granted: status == .authorized))
        }
        pendingPreviewTask = task
    }

    private func startPreviewPreparation() {
        guard let previewID = pendingPreviewID else { return }
        pendingPreviewTask?.cancel()
        let task = Task { [weak self] in
            guard let self else { return }
            await self.preparePreview(previewID: previewID)
        }
        pendingPreviewTask = task
    }

    private func validatePublishingConfiguration() {
        guard let preview = previewRuntime else { return }
        let previewID = preview.id
        let orientation = machine.state.orientation
        setPreviewOperation(for: previewID) { controller, engine in
            let result = await engine.validatePublishingConfiguration(
                profile: controller.profile,
                orientation: orientation
            )
            guard await controller.isCurrentPreview(previewID) else { return }
            await controller.send(.configurationValidated(result))
        }
    }

    private func preparePreview(previewID: PreviewSessionID) async {
        var createdEngine: (any StreamingEngine)?
        do {
            let newEngine = try await engineFactory.makeEngine()
            createdEngine = newEngine
            guard isPendingPreview(previewID) else {
                await newEngine.stopPreview()
                return
            }

            let capabilities = try await newEngine.startPreview(
                profile: profile,
                orientation: machine.state.orientation
            )
            guard isPendingPreview(previewID) else {
                await newEngine.stopPreview()
                return
            }

            pendingPreviewID = nil
            pendingPreviewTask = nil
            previewRuntime = PreviewRuntime(id: previewID, engine: newEngine)
            observeEngine(newEngine, previewID: previewID)
            await idleTimerController.setIdleTimerDisabled(true)
            await startClockOverlay(previewID: previewID)
            guard isCurrentPreview(previewID) else { return }
            send(.previewStarted(capabilities))
        } catch {
            await createdEngine?.stopPreview()
            guard isPendingPreview(previewID) else { return }
            send(.operationFailed(map(error)))
        }
    }

    private func startMicrophonePermissionRequest() {
        guard let broadcastID = broadcastRuntime?.id else { return }
        setBroadcastOperation(for: broadcastID) { controller in
            let current = controller.permissionService.microphoneStatus()
            let status = current == .notDetermined
                ? await controller.permissionService.requestMicrophoneAccess()
                : current
            guard await controller.isCurrentBroadcast(broadcastID) else { return }
            await controller.send(.microphonePermissionResolved(granted: status == .authorized))
        }
    }

    private func startPublishing(audioMode: AudioInputMode) {
        guard var broadcast = broadcastRuntime,
              let preview = previewRuntime else { return }
        let identity = BroadcastConnectionIdentity(
            broadcastID: broadcast.id,
            attemptID: ConnectionAttemptID()
        )
        broadcast.attemptID = identity.attemptID
        broadcastRuntime = broadcast

        setBroadcastOperation(for: broadcast.id) { controller in
            let activeConfiguration = ActiveStreamConfiguration(
                connectionIdentity: identity,
                destination: controller.destination,
                profile: controller.profile
            )
            do {
                let actualAudioInput = try await preview.engine.startPublishing(
                    configuration: activeConfiguration,
                    audioInput: audioMode
                )
                guard await controller.isCurrentConnection(identity, previewID: preview.id) else { return }
                await controller.send(.publishStarted(actualAudioInput))
            } catch {
                guard await controller.isCurrentConnection(identity, previewID: preview.id) else { return }
                await controller.send(.operationFailed(controller.map(error)))
            }
        }
    }

    private func setBroadcastOperation(
        for broadcastID: BroadcastSessionID,
        operation: @escaping @Sendable (StreamSessionController) async -> Void
    ) {
        guard var broadcast = broadcastRuntime, broadcast.id == broadcastID else { return }
        broadcast.operationTask?.cancel()
        let task = Task { [weak self] in
            guard let self else { return }
            await operation(self)
        }
        broadcast.operationTask = task
        broadcastRuntime = broadcast
    }

    private func beginBroadcastTeardown() {
        let broadcast = retireBroadcastRuntime()
        let engine = previewRuntime?.engine
        let teardownID = UUID()
        broadcastTeardownID = teardownID
        broadcastTeardownTask?.cancel()
        broadcastTeardownTask = Task { [weak self] in
            guard let self else { return }
            await broadcast?.operationTask?.value
            await engine?.stopPublishing()
            await self.finishBroadcastTeardown(teardownID)
        }
    }

    private func finishBroadcastTeardown(_ teardownID: UUID) {
        guard broadcastTeardownID == teardownID else { return }
        broadcastTeardownID = nil
        broadcastTeardownTask = nil
        engineMetrics = EngineMetrics(actualFPS: nil, outgoingBitrate: nil)
        send(.stopFinished)
    }

    private func beginPreviewTeardown() {
        let pendingTask = retirePendingPreview()
        let preview = retirePreviewRuntime()
        let broadcast = retireBroadcastRuntime()
        let existingBroadcastTeardown = broadcastTeardownTask
        broadcastTeardownID = nil
        existingBroadcastTeardown?.cancel()
        broadcastTeardownTask = nil
        let teardownID = UUID()
        previewTeardownID = teardownID
        previewTeardownTask?.cancel()
        previewTeardownTask = Task { [weak self] in
            guard let self else { return }
            await self.clockOverlayCoordinator.stop()
            await broadcast?.operationTask?.value
            await pendingTask?.value
            await preview?.operationTask?.value
            await existingBroadcastTeardown?.value
            await preview?.engine.stopPreview()
            await self.idleTimerController.setIdleTimerDisabled(false)
            await self.finishPreviewTeardown(teardownID)
        }
    }

    private func finishPreviewTeardown(_ teardownID: UUID) {
        guard previewTeardownID == teardownID else { return }
        previewTeardownID = nil
        previewTeardownTask = nil
        clockText = nil
        engineMetrics = EngineMetrics(actualFPS: nil, outgoingBitrate: nil)
        send(.stopFinished)
    }

    private func switchCamera(to position: CameraPosition) {
        guard let preview = previewRuntime else { return }
        setPreviewOperation(for: preview.id) { controller, engine in
            do {
                try await engine.switchCamera(to: position)
                guard await controller.isCurrentPreview(preview.id) else { return }
                await controller.clearTransientFailure()
                await controller.send(.cameraSwitched(position))
            } catch {
                guard await controller.isCurrentPreview(preview.id) else { return }
                await controller.setTransientFailure(controller.map(error))
            }
        }
    }

    private func setMicrophoneMuted(_ isMuted: Bool) {
        guard let broadcastID = broadcastRuntime?.id,
              let engine = previewRuntime?.engine else { return }
        setBroadcastOperation(for: broadcastID) { controller in
            do {
                try await engine.setMicrophoneMuted(isMuted)
                guard await controller.isCurrentBroadcast(broadcastID) else { return }
                await controller.clearTransientFailure()
            } catch {
                guard await controller.isCurrentBroadcast(broadcastID) else { return }
                await controller.setTransientFailure(controller.map(error))
            }
        }
    }

    private func reconfigureVideo(_ geometry: OutputGeometry) {
        guard let preview = previewRuntime else { return }
        setPreviewOperation(for: preview.id) { controller, engine in
            do {
                let result = try await engine.reconfigureVideo(geometry: geometry)
                guard await controller.isCurrentPreview(preview.id) else { return }
                if result == .requiresReconnect {
                    await controller.send(.reconfigurationRequiresReconnect)
                } else {
                    await controller.publishSnapshot()
                }
            } catch {
                guard await controller.isCurrentPreview(preview.id) else { return }
                if await controller.isOnline {
                    await controller.send(.reconfigurationRequiresReconnect)
                } else {
                    await controller.setTransientFailure(controller.map(error))
                }
            }
        }
    }

    private func setPreviewOperation(
        for previewID: PreviewSessionID,
        operation: @escaping @Sendable (StreamSessionController, any StreamingEngine) async -> Void
    ) {
        guard var preview = previewRuntime, preview.id == previewID else { return }
        preview.operationTask?.cancel()
        let engine = preview.engine
        let task = Task { [weak self] in
            guard let self else { return }
            await operation(self, engine)
        }
        preview.operationTask = task
        previewRuntime = preview
    }

    private func scheduleReconnect(attempt: Int, delay: Duration) {
        guard var broadcast = broadcastRuntime else { return }
        let broadcastID = broadcast.id
        broadcast.reconnectTask?.cancel()
        broadcast.reconnectTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.clock.sleep(for: delay)
            } catch {
                return
            }
            guard await self.isCurrentBroadcast(broadcastID),
                  await self.currentReconnectAttempt == attempt else { return }
            await self.send(.retryTimerFired)
        }
        broadcastRuntime = broadcast
    }

    private func observeEngine(_ engine: any StreamingEngine, previewID: PreviewSessionID) {
        guard var preview = previewRuntime, preview.id == previewID else { return }
        preview.eventTask?.cancel()
        preview.eventTask = Task { [weak self] in
            let disconnections = await engine.disconnections()
            for await identity in disconnections {
                guard let self, await self.isCurrentPreview(previewID) else { return }
                guard await self.isCurrentConnection(identity, previewID: previewID) else { continue }
                await self.send(.connectionLost)
            }
        }
        previewRuntime = preview
    }

    private func startClockOverlay(previewID: PreviewSessionID) async {
        await clockOverlayCoordinator.start { [weak self] text in
            guard let self else { return }
            await self.receiveClockText(text, previewID: previewID)
        }
        guard isCurrentPreview(previewID) else {
            await clockOverlayCoordinator.stop()
            return
        }
    }

    private func receiveClockText(_ text: String, previewID: PreviewSessionID) async {
        guard let preview = previewRuntime, preview.id == previewID else { return }
        clockText = text
        publishSnapshot()
        await preview.engine.applyClockOverlay(text)
    }

    private func synchronizeRuntime(previousPhase: StreamSessionPhase, currentPhase: StreamSessionPhase) {
        if currentPhase == .online, previousPhase != .online,
           var broadcast = broadcastRuntime {
            broadcast.startedAt = broadcast.startedAt ?? clock.now
            let broadcastID = broadcast.id
            broadcastRuntime = broadcast
            startMetrics(for: broadcastID)
        }
    }

    private func startMetrics(for broadcastID: BroadcastSessionID) {
        guard var broadcast = broadcastRuntime, broadcast.id == broadcastID else { return }
        broadcast.metricsTask?.cancel()
        broadcast.metricsTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                guard await self.isCurrentBroadcast(broadcastID) else { return }
                await self.collectMetrics(for: broadcastID)
                do {
                    try await self.clock.sleep(for: .seconds(1))
                } catch {
                    return
                }
            }
        }
        broadcastRuntime = broadcast
    }

    private func collectMetrics(for broadcastID: BroadcastSessionID) async {
        guard isCurrentBroadcast(broadcastID), let engine = previewRuntime?.engine else { return }
        let metrics = await engine.currentMetrics()
        guard isCurrentBroadcast(broadcastID) else { return }
        engineMetrics = metrics
        publishSnapshot()
    }

    private func retirePendingPreview() -> Task<Void, Never>? {
        let task = pendingPreviewTask
        pendingPreviewID = nil
        pendingPreviewTask?.cancel()
        pendingPreviewTask = nil
        return task
    }

    private func retirePreviewRuntime() -> PreviewRuntime? {
        let preview = previewRuntime
        preview?.operationTask?.cancel()
        preview?.eventTask?.cancel()
        previewRuntime = nil
        return preview
    }

    private func retireBroadcastRuntime() -> BroadcastRuntime? {
        let broadcast = broadcastRuntime
        broadcast?.operationTask?.cancel()
        broadcast?.reconnectTask?.cancel()
        broadcast?.metricsTask?.cancel()
        broadcastRuntime = nil
        return broadcast
    }

    private func isPendingPreview(_ id: PreviewSessionID) -> Bool {
        pendingPreviewID == id
    }

    private func isCurrentPreview(_ id: PreviewSessionID) -> Bool {
        previewRuntime?.id == id
    }

    private func isCurrentBroadcast(_ id: BroadcastSessionID) -> Bool {
        broadcastRuntime?.id == id
    }

    private func isCurrentConnection(
        _ identity: BroadcastConnectionIdentity,
        previewID: PreviewSessionID
    ) -> Bool {
        guard previewRuntime?.id == previewID,
              let broadcast = broadcastRuntime else { return false }
        return broadcast.id == identity.broadcastID && broadcast.attemptID == identity.attemptID
    }

    private var currentReconnectAttempt: Int {
        machine.state.reconnectAttempt
    }

    private var isOnline: Bool {
        machine.state.phase == .online
    }

    private func clearTransientFailure() {
        transientFailure = nil
        publishSnapshot()
    }

    private func setTransientFailure(_ failure: StreamFailure) {
        transientFailure = failure
        publishSnapshot()
    }

    private func makeSnapshot() -> StreamSessionSnapshot {
        let duration = broadcastRuntime?.startedAt.map { clock.now - $0 } ?? .zero
        let state = machine.state
        return StreamSessionSnapshot(
            phase: state.phase,
            cameraCapabilities: state.cameraCapabilities,
            microphoneState: state.microphoneState,
            orientation: state.orientation,
            duration: duration,
            endpoint: destination.endpoint,
            profile: profile,
            engineMetrics: state.cameraCapabilities == nil ? nil : engineMetrics,
            reconnectAttempt: state.reconnectAttempt,
            failure: transientFailure ?? state.failure,
            clockText: clockText
        )
    }

    private func publishSnapshot() {
        let snapshot = makeSnapshot()
        for continuation in subscribers.values {
            continuation.yield(snapshot)
        }
    }

    private func removeSubscriber(_ id: UUID) {
        subscribers[id] = nil
    }

    private nonisolated func map(_ error: any Error) -> StreamFailure {
        if let failure = error as? StreamFailure { return failure }
        return .internalFailure(String(describing: error))
    }
}
