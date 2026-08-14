//
//  StreamModels.swift
//  StreamTestStudy
//
//  Created by a.titov on 15.08.2026.
//

import Foundation

struct PreviewSessionID: Equatable, Sendable {
    let rawValue: UUID

    init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }
}

struct BroadcastSessionID: Equatable, Sendable {
    let rawValue: UUID

    init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }
}

struct ConnectionAttemptID: Equatable, Sendable {
    let rawValue: UUID

    init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }
}

struct BroadcastConnectionIdentity: Equatable, Sendable {
    let broadcastID: BroadcastSessionID
    let attemptID: ConnectionAttemptID
}

struct StreamKey: Sendable, CustomStringConvertible {
    private let rawValue: String

    init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    var description: String { "[REDACTED]" }

    func use<Value>(_ body: (String) throws -> Value) rethrows -> Value {
        try body(rawValue)
    }
}

struct StreamDestination: Sendable {
    let endpoint: URL
    let streamKey: StreamKey

    func publishingURL() throws -> URL {
        try streamKey.use { key in
            let endpointString = endpoint.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let url = URL(string: endpointString + "/" + key) else {
                throw StreamFailure.invalidDestination
            }
            return url
        }
    }
}

struct VideoSize: Equatable, Sendable {
    let width: Int
    let height: Int

    var displayValue: String { "\(width)×\(height)" }
}

struct StreamProfile: Sendable {
    let portraitSize: VideoSize
    let landscapeSize: VideoSize
    let frameRate: Int
    let videoBitrate: Int
    let audioBitrate: Int
    let audioSampleRate: Double
    let keyFrameIntervalSeconds: Int

    static let standard = StreamProfile(
        portraitSize: VideoSize(width: 720, height: 1280),
        landscapeSize: VideoSize(width: 1280, height: 720),
        frameRate: 30,
        videoBitrate: 2_500_000,
        audioBitrate: 128_000,
        audioSampleRate: 48_000,
        keyFrameIntervalSeconds: 2
    )

    func size(for orientation: VideoOrientation) -> VideoSize {
        orientation.isPortrait ? portraitSize : landscapeSize
    }
}

enum StreamConfigurationIssue: Equatable, Sendable {
    case cameraFormatUnavailable(size: VideoSize, frameRate: Int)
    case h264Unavailable
    case aacUnavailable(sampleRate: Double, channels: Int)
    case videoEncoderRejected
    case audioEncoderRejected

    var userMessage: String {
        switch self {
        case .cameraFormatUnavailable(let size, let frameRate):
            "This device camera does not support \(size.displayValue) at \(frameRate) fps."
        case .h264Unavailable:
            "H.264 video encoding is not available on this device."
        case .aacUnavailable(let sampleRate, let channels):
            "AAC audio at \(Int(sampleRate / 1_000)) kHz and \(channels)-channel output is not available."
        case .videoEncoderRejected:
            "The device or streaming SDK rejected the selected video settings."
        case .audioEncoderRejected:
            "The device or streaming SDK rejected the selected audio settings."
        }
    }
}

struct StreamValidationResult: Equatable, Sendable {
    let issues: [StreamConfigurationIssue]

    static let valid = StreamValidationResult(issues: [])

    var isValid: Bool { issues.isEmpty }
}

struct ActiveStreamConfiguration: Sendable {
    let connectionIdentity: BroadcastConnectionIdentity
    let destination: StreamDestination
    let profile: StreamProfile
}

enum CameraPosition: CaseIterable, Hashable, Sendable {
    case front
    case back

    var alternate: CameraPosition {
        switch self {
        case .front: .back
        case .back: .front
        }
    }
}

struct CameraCapabilities: Equatable, Sendable {
    let availablePositions: Set<CameraPosition>
    let activePosition: CameraPosition

    var canSwitchCamera: Bool {
        availablePositions.count > 1
    }
}

enum VideoOrientation: Equatable, Sendable {
    case portrait
    case landscapeLeft
    case landscapeRight

    var isPortrait: Bool { self == .portrait }
}

struct OutputGeometry: Equatable, Sendable {
    let orientation: VideoOrientation
    let size: VideoSize
}

enum AudioInputMode: Equatable, Sendable {
    case microphone
    case mutedMicrophone
    case silence
}

enum MicrophoneState: Equatable, Sendable {
    case unknown
    case active
    case mutedByUser
    case silentPermissionDenied
    case silentUnavailable

    var isMuted: Bool {
        switch self {
        case .mutedByUser, .silentPermissionDenied, .silentUnavailable:
            true
        case .unknown, .active:
            false
        }
    }
}

enum BroadcastStatus: String, Equatable, Sendable {
    case offline = "Offline"
    case connecting = "Connecting"
    case online = "Online"
    case reconnecting = "Reconnecting"
    case error = "Error"
}

enum StreamFailure: Error, Equatable, Sendable {
    case cameraPermissionDenied
    case cameraUnavailable
    case invalidDestination
    case unsupportedConfiguration([StreamConfigurationIssue])
    case authenticationRejected
    case serverRejected
    case connectionLost
    case internalFailure(String)

    var isRetryable: Bool {
        switch self {
        case .connectionLost:
            true
        default:
            false
        }
    }

    var userMessage: String {
        switch self {
        case .cameraPermissionDenied:
            return "Camera access is required. Enable it in Settings and try again."
        case .cameraUnavailable:
            return "A compatible camera is not available on this device."
        case .invalidDestination:
            return "Enter a valid RTMP or RTMPS server URL and stream key."
        case .unsupportedConfiguration(let issues):
            let messages = issues.map(\.userMessage).joined(separator: " ")
            return messages.isEmpty
                ? "The selected stream configuration is not supported on this device."
                : messages
        case .authenticationRejected:
            return "The streaming service rejected the stream key."
        case .serverRejected:
            return "The streaming server rejected this broadcast."
        case .connectionLost:
            return "The stream connection was lost. Check your connection and start the stream again."
        case .internalFailure:
            return "StreamTestStudy could not complete the operation. Please try again."
        }
    }
}

extension Int {
    var bitrateDisplayValue: String {
        if self >= 1_000_000 {
            return String(format: "%.1f Mbps", Double(self) / 1_000_000)
        }
        return "\(self / 1_000) Kbps"
    }
}
