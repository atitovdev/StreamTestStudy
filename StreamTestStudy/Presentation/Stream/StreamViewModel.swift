//
//  StreamViewModel.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import Foundation

@MainActor
final class StreamViewModel {
    enum PrimaryAction {
        case startPreview
        case startStream
        case stopStream
    }

    struct PrimaryButtonState {
        let title: String
        let symbol: String
        let action: PrimaryAction?
        let isDestructive: Bool

        init(
            title: String,
            symbol: String,
            action: PrimaryAction?,
            isDestructive: Bool = false
        ) {
            self.title = title
            self.symbol = symbol
            self.action = action
            self.isDestructive = isDestructive
        }

        var isEnabled: Bool { action != nil }
    }

    struct State {
        let status: BroadcastStatus
        let statusDetail: String
        let durationText: String
        let primaryButton: PrimaryButtonState
        let previewIsVisible: Bool
        let stopPreviewVisible: Bool
        let cameraSwitchVisible: Bool
        let cameraSwitchEnabled: Bool
        let microphoneVisible: Bool
        let microphoneEnabled: Bool
        let microphoneMuted: Bool
        let editDestinationEnabled: Bool
        let warningMessage: String?
        let clockText: String?
        let failure: StreamFailure?
    }

    var onStateChange: ((State) -> Void)?
    var onEditDestination: (() -> Void)?

    private let controller: StreamSessionController
    private var observationTask: Task<Void, Never>?
    private(set) var state: State? {
        didSet {
            if let state {
                onStateChange?(state)
            }
        }
    }

    init(controller: StreamSessionController) {
        self.controller = controller
    }

    deinit {
        observationTask?.cancel()
    }

    func start() {
        observationTask?.cancel()
        observationTask = Task { [weak self, controller] in
            let snapshots = await controller.snapshots()
            for await snapshot in snapshots {
                guard let self, !Task.isCancelled else { return }
                state = Self.makeState(snapshot)
            }
        }
    }

    func primaryTapped() {
        guard let action = state?.primaryButton.action else { return }
        let event: StreamSessionEvent
        switch action {
        case .startPreview: event = .startPreview
        case .startStream: event = .startStream
        case .stopStream: event = .stopStream
        }
        Task { await controller.send(event) }
    }

    func stopPreviewTapped() {
        Task { await controller.send(.stopPreview) }
    }

    func cameraSwitchTapped() {
        Task { await controller.send(.switchCamera) }
    }

    func microphoneTapped() {
        Task { await controller.send(.toggleMicrophone) }
    }

    func editDestinationTapped() {
        guard state?.editDestinationEnabled == true else { return }
        onEditDestination?()
    }

    func orientationChanged(_ orientation: VideoOrientation) {
        Task { await controller.send(.orientationChanged(orientation)) }
    }

    private static func makeState(_ snapshot: StreamSessionSnapshot) -> State {
        let primary: PrimaryButtonState
        let detail: String
        let previewVisible: Bool

        switch snapshot.phase {
        case .idle:
            primary = PrimaryButtonState(
                title: "Start Preview",
                symbol: "camera.fill",
                action: .startPreview
            )
            detail = "Preview is off"
            previewVisible = false
        case .requestingCameraPermission:
            primary = PrimaryButtonState(
                title: "Requesting Camera…",
                symbol: "camera.fill",
                action: nil
            )
            detail = "Waiting for camera access"
            previewVisible = false
        case .preparingPreview:
            primary = PrimaryButtonState(
                title: "Starting Preview…",
                symbol: "camera.fill",
                action: nil
            )
            detail = "Preparing camera"
            previewVisible = true
        case .previewing:
            primary = PrimaryButtonState(
                title: "Start Stream",
                symbol: "dot.radiowaves.left.and.right",
                action: .startStream
            )
            detail = "Preview ready"
            previewVisible = true
        case .validatingConfiguration:
            primary = PrimaryButtonState(
                title: "Validating Stream…",
                symbol: "checkmark.shield.fill",
                action: .stopStream,
                isDestructive: true
            )
            detail = "Checking device and encoder support"
            previewVisible = true
        case .requestingMicrophonePermission:
            primary = PrimaryButtonState(
                title: "Cancel Stream",
                symbol: "stop.fill",
                action: .stopStream,
                isDestructive: true
            )
            detail = "Waiting for microphone access"
            previewVisible = true
        case .connecting:
            primary = PrimaryButtonState(
                title: "Stop Stream",
                symbol: "stop.fill",
                action: .stopStream,
                isDestructive: true
            )
            detail = "Connecting to destination"
            previewVisible = true
        case .online:
            primary = PrimaryButtonState(
                title: "Stop Stream",
                symbol: "stop.fill",
                action: .stopStream,
                isDestructive: true
            )
            detail = "Broadcast is live"
            previewVisible = true
        case .reconnecting:
            primary = PrimaryButtonState(
                title: "Stop Stream",
                symbol: "stop.fill",
                action: .stopStream,
                isDestructive: true
            )
            detail = "Connection interrupted"
            previewVisible = true
        case .stopping(let destination):
            let title = destination == .preview ? "Stopping Stream…" : "Stopping Preview…"
            primary = PrimaryButtonState(
                title: title,
                symbol: "stop.fill",
                action: nil,
                isDestructive: true
            )
            detail = "Finishing safely"
            previewVisible = true
        case .failed:
            primary = PrimaryButtonState(
                title: "Retry Preview",
                symbol: "arrow.clockwise",
                action: .startPreview
            )
            detail = "Action needed"
            previewVisible = false
        }

        let canControlCamera: Bool
        switch snapshot.phase {
        case .previewing, .requestingMicrophonePermission, .connecting, .online, .reconnecting:
            canControlCamera = true
        default:
            canControlCamera = false
        }

        let editEnabled: Bool
        switch snapshot.phase {
        case .idle, .previewing, .failed:
            editEnabled = true
        default:
            editEnabled = false
        }

        let warning: String?
        switch snapshot.microphoneState {
        case .silentPermissionDenied:
            warning = "Microphone access is off. Silent AAC is being published."
        case .silentUnavailable:
            warning = "Microphone is unavailable. Silent AAC is being published."
        default:
            warning = snapshot.failure?.userMessage
        }

        return State(
            status: snapshot.broadcastStatus,
            statusDetail: detail,
            durationText: format(snapshot.duration),
            primaryButton: primary,
            previewIsVisible: previewVisible,
            stopPreviewVisible: snapshot.phase == .previewing,
            cameraSwitchVisible: snapshot.cameraCapabilities?.canSwitchCamera == true,
            cameraSwitchEnabled: canControlCamera,
            microphoneVisible: snapshot.phase == .online,
            microphoneEnabled: snapshot.phase == .online && {
                switch snapshot.microphoneState {
                case .active, .mutedByUser: true
                default: false
                }
            }(),
            microphoneMuted: snapshot.microphoneState.isMuted,
            editDestinationEnabled: editEnabled,
            warningMessage: warning,
            clockText: snapshot.clockText,
            failure: snapshot.failure
        )
    }

    private static func format(_ duration: Duration) -> String {
        let seconds = max(0, duration.components.seconds)
        let hours = seconds / 3_600
        let minutes = (seconds % 3_600) / 60
        let remainder = seconds % 60
        return String(format: "%02lld:%02lld:%02lld", hours, minutes, remainder)
    }
}
