//
//  SilentAudioSource.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

import AVFoundation
import HaishinKit

actor SilentAudioSource {
    private let mixer: MediaMixer
    private var task: Task<Void, Never>?

    init(mixer: MediaMixer) {
        self.mixer = mixer
    }

    func start(sampleRate: Double, channels: AVAudioChannelCount = 2) throws {
        stop()
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: sampleRate,
            channels: channels,
            interleaved: false
        ) else {
            throw StreamFailure.internalFailure("Unable to create silent audio format")
        }

        let frames: AVAudioFrameCount = 1_024
        task = Task { [mixer] in
            var sampleTime: AVAudioFramePosition = 0
            let interval = Duration.seconds(Double(frames) / sampleRate)
            let clock = ContinuousClock()

            while !Task.isCancelled {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
                buffer.frameLength = frames
                if let channels = buffer.int16ChannelData {
                    for channel in 0..<Int(format.channelCount) {
                        channels[channel].initialize(repeating: 0, count: Int(frames))
                    }
                }
                let time = AVAudioTime(sampleTime: sampleTime, atRate: sampleRate)
                await mixer.append(buffer, when: time)
                sampleTime += AVAudioFramePosition(frames)
                do {
                    try await clock.sleep(for: interval)
                } catch {
                    return
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
