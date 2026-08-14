//
//  StreamSessionStateMachine.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

import Foundation

enum IdleReason: Equatable, Sendable {
    case initial
    case userStoppedPreview
    case enteredBackground
}

enum StopDestination: Equatable, Sendable {
    case preview
    case idle(IdleReason)
}

enum StreamSessionPhase: Equatable, Sendable {
    case idle(IdleReason)
    case requestingCameraPermission
    case preparingPreview
    case previewing
    case validatingConfiguration
    case requestingMicrophonePermission
    case connecting
    case online
    case reconnecting
    case stopping(StopDestination)
    case failed(StreamFailure)

    var broadcastStatus: BroadcastStatus {
        switch self {
        case .idle, .requestingCameraPermission, .preparingPreview, .previewing, .stopping:
            .offline
        case .validatingConfiguration, .requestingMicrophonePermission, .connecting:
            .connecting
        case .online:
            .online
        case .reconnecting:
            .reconnecting
        case .failed:
            .error
        }
    }
}

struct StreamMachineState: Equatable, Sendable {
    var phase: StreamSessionPhase = .idle(.initial)
    var orientation: VideoOrientation = .portrait
    var cameraCapabilities: CameraCapabilities?
    var microphoneState: MicrophoneState = .unknown
    var reconnectAttempt = 0
    var failure: StreamFailure?
}

enum StreamSessionEvent: Equatable, Sendable {
    case startPreview
    case cameraPermissionResolved(granted: Bool)
    case previewStarted(CameraCapabilities)
    case startStream
    case configurationValidated(StreamValidationResult)
    case microphonePermissionResolved(granted: Bool)
    case publishStarted(AudioInputMode)
    case operationFailed(StreamFailure)
    case connectionLost
    case retryTimerFired
    case stopStream
    case stopPreview
    case stopFinished
    case switchCamera
    case cameraSwitched(CameraPosition)
    case toggleMicrophone
    case orientationChanged(VideoOrientation)
    case reconfigurationRequiresReconnect
    case enteredBackground
}

enum StreamCommand: Equatable, Sendable {
    case requestCameraPermission
    case startPreview
    case validatePublishingConfiguration
    case requestMicrophonePermission
    case startPublishing(AudioInputMode)
    case stopPublishing
    case stopEverything
    case switchCamera(CameraPosition)
    case setMicrophoneMuted(Bool)
    case reconfigureVideo(OutputGeometry)
    case scheduleReconnect(attempt: Int, delay: Duration)
}

struct StreamSessionStateMachine: Sendable {
    private(set) var state = StreamMachineState()
    let profile: StreamProfile
    let reconnectPolicy: ReconnectPolicy

    init(
        profile: StreamProfile = .standard,
        reconnectPolicy: ReconnectPolicy = .standard
    ) {
        self.profile = profile
        self.reconnectPolicy = reconnectPolicy
    }

    mutating func handle(_ event: StreamSessionEvent) -> [StreamCommand] {
        switch event {
        case .startPreview:
            guard state.phase.canStartPreview else { return [] }
            state.failure = nil
            state.reconnectAttempt = 0
            state.phase = .requestingCameraPermission
            return [.requestCameraPermission]

        case .cameraPermissionResolved(let granted):
            guard state.phase == .requestingCameraPermission else { return [] }
            if granted {
                state.phase = .preparingPreview
                return [.startPreview]
            }
            let failure = StreamFailure.cameraPermissionDenied
            state.failure = failure
            state.phase = .failed(failure)
            return []

        case .previewStarted(let capabilities):
            guard state.phase == .preparingPreview else { return [] }
            state.cameraCapabilities = capabilities
            state.phase = .previewing
            return []

        case .startStream:
            guard state.phase == .previewing else { return [] }
            state.failure = nil
            state.reconnectAttempt = 0
            state.phase = .validatingConfiguration
            return [.validatePublishingConfiguration]

        case .configurationValidated(let result):
            guard state.phase == .validatingConfiguration else { return [] }
            guard result.isValid else {
                let failure = StreamFailure.unsupportedConfiguration(result.issues)
                state.failure = failure
                state.phase = .previewing
                return []
            }
            state.phase = .requestingMicrophonePermission
            return [.requestMicrophonePermission]

        case .microphonePermissionResolved(let granted):
            guard state.phase == .requestingMicrophonePermission else { return [] }
            state.phase = .connecting
            state.microphoneState = granted ? .active : .silentPermissionDenied
            let mode: AudioInputMode = granted ? .microphone : .silence
            return [.startPublishing(mode)]

        case .publishStarted(let actualAudioInput):
            guard state.phase == .connecting || state.phase == .reconnecting else { return [] }
            if actualAudioInput == .silence,
               state.microphoneState == .active || state.microphoneState == .mutedByUser {
                state.microphoneState = .silentUnavailable
            }
            state.phase = .online
            state.failure = nil
            state.reconnectAttempt = 0
            return []

        case .operationFailed(let failure):
            return handleFailure(failure)

        case .connectionLost:
            return handleFailure(.connectionLost)

        case .retryTimerFired:
            guard state.phase == .reconnecting else { return [] }
            state.phase = .connecting
            let mode = audioMode(for: state.microphoneState)
            return [.startPublishing(mode)]

        case .stopStream:
            guard state.phase.canStopPublishing else { return [] }
            state.failure = nil
            state.phase = .stopping(.preview)
            state.reconnectAttempt = 0
            return [.stopPublishing]

        case .stopPreview:
            guard state.phase.canStopPreview else { return [] }
            state.phase = .stopping(.idle(.userStoppedPreview))
            return [.stopEverything]

        case .enteredBackground:
            if case .stopping(.idle) = state.phase { return [] }
            guard state.phase.hasActiveResources else { return [] }
            state.phase = .stopping(.idle(.enteredBackground))
            return [.stopEverything]

        case .stopFinished:
            guard case .stopping(let destination) = state.phase else { return [] }
            switch destination {
            case .preview:
                state.phase = .previewing
            case .idle(let reason):
                state.phase = .idle(reason)
                state.cameraCapabilities = nil
                state.microphoneState = .unknown
            }
            return []

        case .switchCamera:
            guard state.phase.allowsCameraControl,
                  let capabilities = state.cameraCapabilities,
                  capabilities.canSwitchCamera else { return [] }
            return [.switchCamera(capabilities.activePosition.alternate)]

        case .cameraSwitched(let position):
            guard let capabilities = state.cameraCapabilities else { return [] }
            state.cameraCapabilities = CameraCapabilities(
                availablePositions: capabilities.availablePositions,
                activePosition: position
            )
            return []

        case .toggleMicrophone:
            guard state.phase == .online else { return [] }
            switch state.microphoneState {
            case .active:
                state.microphoneState = .mutedByUser
                return [.setMicrophoneMuted(true)]
            case .mutedByUser:
                state.microphoneState = .active
                return [.setMicrophoneMuted(false)]
            case .unknown, .silentPermissionDenied, .silentUnavailable:
                return []
            }

        case .orientationChanged(let orientation):
            guard state.orientation != orientation else { return [] }
            state.orientation = orientation
            guard state.phase.hasActiveResources else { return [] }
            return [
                .reconfigureVideo(
                    OutputGeometry(orientation: orientation, size: profile.size(for: orientation))
                )
            ]

        case .reconfigurationRequiresReconnect:
            guard state.phase == .online else { return [] }
            state.reconnectAttempt = 1
            state.phase = .reconnecting
            return [.scheduleReconnect(attempt: 1, delay: .zero)]
        }
    }

    private mutating func handleFailure(_ failure: StreamFailure) -> [StreamCommand] {
        guard state.phase == .connecting || state.phase == .online || state.phase == .reconnecting else {
            state.failure = failure
            state.phase = .failed(failure)
            return [.stopEverything]
        }

        if failure.isRetryable {
            let attempt = state.reconnectAttempt + 1
            if let delay = reconnectPolicy.delay(forAttempt: attempt) {
                state.failure = failure
                state.reconnectAttempt = attempt
                state.phase = .reconnecting
                return [.scheduleReconnect(attempt: attempt, delay: delay)]
            }
        }

        state.failure = failure
        state.reconnectAttempt = 0
        state.phase = .stopping(.preview)
        return [.stopPublishing]
    }

    private func audioMode(for state: MicrophoneState) -> AudioInputMode {
        switch state {
        case .active:
            .microphone
        case .mutedByUser:
            .mutedMicrophone
        case .silentPermissionDenied:
            .silence
        case .silentUnavailable, .unknown:
            .silence
        }
    }
}

private extension StreamSessionPhase {
    var canStartPreview: Bool {
        switch self {
        case .idle, .failed:
            true
        default:
            false
        }
    }

    var canStopPublishing: Bool {
        switch self {
        case .validatingConfiguration, .requestingMicrophonePermission, .connecting, .online, .reconnecting:
            true
        default:
            false
        }
    }

    var canStopPreview: Bool {
        switch self {
        case .preparingPreview, .previewing, .validatingConfiguration, .requestingMicrophonePermission, .connecting, .online, .reconnecting:
            true
        default:
            false
        }
    }

    var hasActiveResources: Bool {
        switch self {
        case .preparingPreview, .previewing, .validatingConfiguration, .requestingMicrophonePermission, .connecting, .online, .reconnecting, .stopping:
            true
        default:
            false
        }
    }

    var allowsCameraControl: Bool {
        switch self {
        case .previewing, .validatingConfiguration, .connecting, .online, .reconnecting:
            true
        default:
            false
        }
    }
}
