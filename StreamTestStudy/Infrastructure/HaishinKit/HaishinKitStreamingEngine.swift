//
//  HaishinKitStreamingEngine.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

@preconcurrency import AVFoundation
import HaishinKit
import RTMPHaishinKit
import UIKit
import VideoToolbox

actor HaishinKitStreamingEngine: StreamingEngine {
    private let mixer = MediaMixer()
    private let previewTarget: HaishinKitPreviewTarget
    private lazy var silentAudioSource = SilentAudioSource(mixer: mixer)

    private var session: (any Session)?
    private var stream: (any StreamConvertible)?
    private var rtmpStream: RTMPStream?
    private var metricsStrategy: MetricsBitRateStrategy?
    private var activeConnectionIdentity: BroadcastConnectionIdentity?
    private let disconnectionEvents: AsyncStream<BroadcastConnectionIdentity>
    private let disconnectionContinuation: AsyncStream<BroadcastConnectionIdentity>.Continuation
    private var currentGeometry = OutputGeometry(
        orientation: .portrait,
        size: StreamProfile.standard.portraitSize
    )
    private var currentPosition = CameraPosition.back
    private var isStoppingPublishing = false
    @ScreenActor private var clockObject: ImageScreenObject?

    init(previewTarget: HaishinKitPreviewTarget) {
        let events = AsyncStream<BroadcastConnectionIdentity>.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
        self.previewTarget = previewTarget
        disconnectionEvents = events.stream
        disconnectionContinuation = events.continuation
    }

    func startPreview(
        profile: StreamProfile,
        orientation: VideoOrientation
    ) async throws -> CameraCapabilities {
        currentGeometry = OutputGeometry(orientation: orientation, size: profile.size(for: orientation))

        let cameras = availableCameras()
        guard !cameras.isEmpty else { throw StreamFailure.cameraUnavailable }
        let selected: CameraPosition = cameras.contains(.back) ? .back : .front
        guard let device = captureDevice(for: selected) else { throw StreamFailure.cameraUnavailable }
        currentPosition = selected

        await mixer.setSessionPreset(.hd1280x720)
        var mixerSettings = await mixer.videoMixerSettings
        mixerSettings.mode = .offscreen
        mixerSettings.mainTrack = 0
        await mixer.setVideoMixerSettings(mixerSettings)
        try await mixer.setFrameRate(Double(profile.frameRate))
        try await mixer.attachVideo(device, track: 0) { unit in
            unit.isVideoMirrored = false
            unit.preferredVideoStabilizationMode = .standard
        }
        await mixer.setVideoOrientation(captureOrientation(for: orientation))
        await configureScreen(size: currentGeometry.size)
        let previewView = previewTarget.view
        await mixer.addOutput(previewView)
        await updatePreviewMirroring()
        await mixer.startRunning()

        return CameraCapabilities(availablePositions: cameras, activePosition: selected)
    }

    func validatePublishingConfiguration(
        profile: StreamProfile,
        orientation: VideoOrientation
    ) async -> StreamValidationResult {
        var issues: [StreamConfigurationIssue] = []
        let requestedSize = profile.size(for: orientation)
        let targetWidth = max(requestedSize.width, requestedSize.height)
        let targetHeight = min(requestedSize.width, requestedSize.height)
        let requestedFrameRate = Double(profile.frameRate)

        guard let device = captureDevice(for: currentPosition) else {
            issues.append(.cameraFormatUnavailable(
                size: requestedSize,
                frameRate: profile.frameRate
            ))
            return StreamValidationResult(issues: issues)
        }

        let supportsCameraConfiguration = device.formats.contains { format in
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let formatWidth = max(Int(dimensions.width), Int(dimensions.height))
            let formatHeight = min(Int(dimensions.width), Int(dimensions.height))
            let supportsDimensions = formatWidth >= targetWidth && formatHeight >= targetHeight
            let supportsFrameRate = format.videoSupportedFrameRateRanges.contains { range in
                range.minFrameRate <= requestedFrameRate && requestedFrameRate <= range.maxFrameRate
            }
            return supportsDimensions && supportsFrameRate
        }

        if !supportsCameraConfiguration {
            issues.append(.cameraFormatUnavailable(
                size: requestedSize,
                frameRate: profile.frameRate
            ))
        }

        if !supportsH264Configuration(size: requestedSize) {
            issues.append(.h264Unavailable)
        }

        if AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: profile.audioSampleRate,
            channels: 2,
            interleaved: false
        ) == nil {
            issues.append(.aacUnavailable(
                sampleRate: profile.audioSampleRate,
                channels: 2
            ))
        }

        return StreamValidationResult(issues: issues)
    }

    private func supportsH264Configuration(size: VideoSize) -> Bool {
        var compressionSession: VTCompressionSession?
        let creationStatus = VTCompressionSessionCreate(
            allocator: nil,
            width: Int32(size.width),
            height: Int32(size.height),
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &compressionSession
        )

        guard creationStatus == noErr, let compressionSession else { return false }
        defer { VTCompressionSessionInvalidate(compressionSession) }

        let profileStatus = VTSessionSetProperty(
            compressionSession,
            key: kVTCompressionPropertyKey_ProfileLevel,
            value: kVTProfileLevel_H264_Baseline_3_1 as CFString
        )
        return profileStatus == noErr
    }

    func startPublishing(
        configuration: ActiveStreamConfiguration,
        audioInput: AudioInputMode
    ) async throws -> AudioInputMode {
        isStoppingPublishing = false
        await stopSessionOnly()
        let connectionIdentity = configuration.connectionIdentity
        let actualAudioInput = try await configureAudio(mode: audioInput, profile: configuration.profile)
        activeConnectionIdentity = connectionIdentity

        let url = try configuration.destination.publishingURL()
        guard let newSession = try await SessionBuilderFactory.shared.make(url)
            .setMode(.publish)
            .build() else {
            throw StreamFailure.internalFailure("Unable to create RTMP session")
        }
        await newSession.setMaxRetryCount(0)
        let newStream = await newSession.stream
        let strategy = MetricsBitRateStrategy(
            videoBitrate: configuration.profile.videoBitrate,
            audioBitrate: configuration.profile.audioBitrate
        )

        var videoSettings = await newStream.videoSettings
        videoSettings.videoSize = CGSize(
            width: currentGeometry.size.width,
            height: currentGeometry.size.height
        )
        videoSettings.bitRate = configuration.profile.videoBitrate
        videoSettings.profileLevel = kVTProfileLevel_H264_Baseline_3_1 as String
        videoSettings.maxKeyFrameIntervalDuration = Int32(configuration.profile.keyFrameIntervalSeconds)
        videoSettings.scalingMode = .trim
        videoSettings.bitRateMode = .average
        do {
            try await newStream.setVideoSettings(videoSettings)
        } catch {
            await cleanupFailedPublishingPreparation()
            throw StreamFailure.unsupportedConfiguration([.videoEncoderRejected])
        }

        let audioSettings = AudioCodecSettings(
            bitRate: configuration.profile.audioBitrate,
            sampleRate: configuration.profile.audioSampleRate,
            format: .aac
        )
        do {
            try await newStream.setAudioSettings(audioSettings)
        } catch {
            await cleanupFailedPublishingPreparation()
            throw StreamFailure.unsupportedConfiguration([.audioEncoderRejected])
        }
        await newStream.setBitRateStrategy(strategy)
        await mixer.addOutput(newStream)

        session = newSession
        stream = newStream
        rtmpStream = newStream as? RTMPStream
        metricsStrategy = strategy

        do {
            try await newSession.connect { [weak self] in
                guard let self else { return }
                Task { await self.handleDisconnected(connectionIdentity) }
            }
        } catch {
            await mixer.removeOutput(newStream)
            if activeConnectionIdentity == connectionIdentity {
                activeConnectionIdentity = nil
                session = nil
                stream = nil
                rtmpStream = nil
                metricsStrategy = nil
            }
            throw map(error)
        }
        return actualAudioInput
    }

    func stopPublishing() async {
        isStoppingPublishing = true
        await stopSessionOnly()
        await silentAudioSource.stop()
        await detachMicrophoneKeepingPreview()
        isStoppingPublishing = false
    }

    func stopPreview() async {
        isStoppingPublishing = true
        await stopSessionOnly()
        await silentAudioSource.stop()
        disconnectionContinuation.finish()
        await mixer.stopRunning()
        try? await mixer.attachAudio(nil)
        try? await mixer.attachVideo(nil, track: 0)
        let previewView = previewTarget.view
        await mixer.removeOutput(previewView)
        await removeClockObject()
        await previewTarget.setMirrored(false)
        isStoppingPublishing = false
    }

    func switchCamera(to position: CameraPosition) async throws {
        guard let device = captureDevice(for: position) else { throw StreamFailure.cameraUnavailable }
        try await mixer.attachVideo(device, track: 0) { unit in
            unit.isVideoMirrored = false
            unit.preferredVideoStabilizationMode = .standard
        }
        currentPosition = position
        await updatePreviewMirroring()
    }

    func setMicrophoneMuted(_ isMuted: Bool) async throws {
        var settings = await mixer.audioMixerSettings
        settings.isMuted = isMuted
        await mixer.setAudioMixerSettings(settings)
    }

    func reconfigureVideo(geometry: OutputGeometry) async throws -> VideoReconfigurationResult {
        currentGeometry = geometry
        await mixer.setVideoOrientation(captureOrientation(for: geometry.orientation))
        await configureScreen(size: geometry.size)

        guard let stream else { return .applied }
        do {
            var settings = await stream.videoSettings
            settings.videoSize = CGSize(width: geometry.size.width, height: geometry.size.height)
            try await stream.setVideoSettings(settings)
            return .applied
        } catch {
            return .requiresReconnect
        }
    }

    func applyClockOverlay(_ text: String?) async {
        guard let text,
              let image = await ClockArtworkRenderer.makeImage(
                text: text,
                outputSize: currentGeometry.size
              ) else {
            await hideClockObject()
            return
        }
        await updateClockObject(image: image, geometry: currentGeometry)
    }

    func currentMetrics() async -> EngineMetrics {
        let fps: Int?
        if let rtmpStream {
            fps = await Int(rtmpStream.currentFPS)
        } else {
            fps = nil
        }
        let bitrate = await metricsStrategy?.currentOutgoingBitrate
        return EngineMetrics(actualFPS: fps, outgoingBitrate: bitrate)
    }

    func disconnections() async -> AsyncStream<BroadcastConnectionIdentity> {
        disconnectionEvents
    }

    private func configureAudio(mode: AudioInputMode, profile: StreamProfile) async throws -> AudioInputMode {
        await silentAudioSource.stop()
        switch mode {
        case .microphone, .mutedMicrophone:
            guard let microphone = AVCaptureDevice.default(for: .audio) else {
                try await startSilence(profile: profile)
                return .silence
            }
            do {
                await mixer.configuration { session in
                    session.automaticallyConfiguresApplicationAudioSession = false
                }
                try configureAudioSession(sampleRate: profile.audioSampleRate)
                await mixer.stopCapturing()
                try await mixer.attachAudio(microphone)
                var mixerSettings = AudioMixerSettings(
                    sampleRate: profile.audioSampleRate,
                    channels: 2,
                    isMuted: mode == .mutedMicrophone
                )
                mixerSettings.maximumNumberOfChannels = 2
                await mixer.setAudioMixerSettings(mixerSettings)
                await mixer.startCapturing()
                return mode
            } catch {
                try await startSilence(profile: profile)
                return .silence
            }
        case .silence:
            try await startSilence(profile: profile)
            return .silence
        }
    }

    private func startSilence(profile: StreamProfile) async throws {
        await mixer.stopCapturing()
        try? await mixer.attachAudio(nil)
        await mixer.startCapturing()
        try await silentAudioSource.start(sampleRate: profile.audioSampleRate)
    }

    private func configureAudioSession(sampleRate: Double) throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .videoRecording, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try audioSession.setPreferredSampleRate(sampleRate)
        try audioSession.setActive(true)
    }

    private func detachMicrophoneKeepingPreview() async {
        await mixer.stopCapturing()
        try? await mixer.attachAudio(nil)
        await mixer.startCapturing()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func cleanupFailedPublishingPreparation() async {
        await silentAudioSource.stop()
        await detachMicrophoneKeepingPreview()
    }

    private func stopSessionOnly() async {
        activeConnectionIdentity = nil
        if let session {
            try? await session.close()
        }
        if let stream {
            await mixer.removeOutput(stream)
        }
        session = nil
        stream = nil
        rtmpStream = nil
        metricsStrategy = nil
    }

    private func handleDisconnected(_ identity: BroadcastConnectionIdentity) {
        guard !isStoppingPublishing, activeConnectionIdentity == identity else { return }
        disconnectionContinuation.yield(identity)
    }

    private func availableCameras() -> Set<CameraPosition> {
        Set(CameraPosition.allCases.filter { captureDevice(for: $0) != nil })
    }

    private func captureDevice(for position: CameraPosition) -> AVCaptureDevice? {
        AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: position == .front ? .front : .back
        )
    }

    private func captureOrientation(for orientation: VideoOrientation) -> AVCaptureVideoOrientation {
        switch orientation {
        case .portrait:
            .portrait
        case .landscapeLeft:
            .landscapeLeft
        case .landscapeRight:
            .landscapeRight
        }
    }

    private func updatePreviewMirroring() async {
        await previewTarget.setMirrored(currentPosition == .front)
    }

    @ScreenActor
    private func configureScreen(size: VideoSize) async {
        mixer.screen.size = CGSize(width: size.width, height: size.height)
        mixer.screen.backgroundColor = UIColor.black.cgColor
    }

    @ScreenActor
    private func updateClockObject(
        image: CGImage,
        geometry: OutputGeometry
    ) async {
        let object: ImageScreenObject
        if let clockObject {
            object = clockObject
        } else {
            let newObject = ImageScreenObject()
            try? mixer.screen.addChild(newObject)
            clockObject = newObject
            object = newObject
        }
        object.cgImage = image
        object.isVisible = true
        object.horizontalAlignment = .right
        object.verticalAlignment = .top
        object.layoutMargin = UIEdgeInsets(
            top: CGFloat(geometry.size.height) * 0.03,
            left: CGFloat(geometry.size.width) * 0.03,
            bottom: 0,
            right: CGFloat(geometry.size.width) * 0.03
        )
    }

    @ScreenActor
    private func hideClockObject() {
        clockObject?.isVisible = false
    }

    @ScreenActor
    private func removeClockObject() async {
        if let clockObject {
            mixer.screen.removeChild(clockObject)
        }
        clockObject = nil
    }

    private func map(_ error: any Error) -> StreamFailure {
        let description = String(describing: error).lowercased()
        if description.contains("badname") || description.contains("noaccess") {
            return .authenticationRejected
        }
        if description.contains("rejected") {
            return .serverRejected
        }
        if description.contains("network") || description.contains("closed") || description.contains("timedout") || description.contains("timed out") {
            return .connectionLost
        }
        return .internalFailure(String(describing: error))
    }
}
