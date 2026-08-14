//
//  StreamDetailsViewModel.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import Foundation

@MainActor
final class StreamDetailsViewModel {
    struct Row {
        let title: String
        let value: String
    }

    struct State {
        let status: BroadcastStatus
        let duration: String
        let rows: [Row]
    }

    var onStateChange: ((State) -> Void)?

    private let controller: StreamSessionController
    private var observationTask: Task<Void, Never>?

    init(controller: StreamSessionController) {
        self.controller = controller
    }

    deinit {
        observationTask?.cancel()
    }

    func start() {
        observationTask = Task { [weak self, controller] in
            let snapshots = await controller.snapshots()
            for await snapshot in snapshots {
                guard let self, !Task.isCancelled else { return }
                onStateChange?(Self.makeState(snapshot))
            }
        }
    }

    private static func makeState(_ snapshot: StreamSessionSnapshot) -> State {
        guard let engineMetrics = snapshot.engineMetrics,
              let camera = snapshot.cameraCapabilities?.activePosition else {
            return State(status: snapshot.broadcastStatus, duration: format(snapshot.duration), rows: [])
        }

        let profile = snapshot.profile
        let actualFPS = engineMetrics.actualFPS.map(String.init) ?? "—"
        let outgoing = engineMetrics.outgoingBitrate?.bitrateDisplayValue ?? "Measuring…"
        let microphone: String
        switch snapshot.microphoneState {
        case .unknown: microphone = "Not started"
        case .active: microphone = "Active"
        case .mutedByUser: microphone = "Muted"
        case .silentPermissionDenied: microphone = "Silent AAC · permission off"
        case .silentUnavailable: microphone = "Silent AAC · unavailable"
        }

        let orientation: String
        switch snapshot.orientation {
        case .portrait: orientation = "Portrait"
        case .landscapeLeft: orientation = "Landscape left"
        case .landscapeRight: orientation = "Landscape right"
        }

        return State(
            status: snapshot.broadcastStatus,
            duration: format(snapshot.duration),
            rows: [
                Row(title: "Destination", value: snapshot.endpoint.host ?? snapshot.endpoint.absoluteString),
                Row(title: "Protocol", value: snapshot.endpoint.scheme?.uppercased() ?? "RTMP"),
                Row(title: "Video", value: "H.264 · \(profile.size(for: snapshot.orientation).displayValue)"),
                Row(title: "Frame rate", value: "\(actualFPS) / \(profile.frameRate) fps"),
                Row(title: "Outgoing bitrate", value: outgoing),
                Row(title: "Target video bitrate", value: profile.videoBitrate.bitrateDisplayValue),
                Row(title: "Audio", value: "AAC-LC · \(profile.audioBitrate.bitrateDisplayValue)"),
                Row(title: "Sample rate", value: "\(Int(profile.audioSampleRate / 1_000)) kHz"),
                Row(title: "Camera", value: camera == .front ? "Front" : "Back"),
                Row(title: "Microphone", value: microphone),
                Row(title: "Orientation", value: orientation),
                Row(title: "Reconnect attempt", value: String(snapshot.reconnectAttempt))
            ]
        )
    }

    private static func format(_ duration: Duration) -> String {
        let seconds = max(0, duration.components.seconds)
        return String(
            format: "%02lld:%02lld:%02lld",
            seconds / 3_600,
            (seconds % 3_600) / 60,
            seconds % 60
        )
    }
}
