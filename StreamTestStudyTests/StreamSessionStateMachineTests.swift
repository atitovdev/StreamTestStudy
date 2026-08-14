//
//  StreamSessionStateMachineTests.swift
//  StreamTestStudyTests
//
//  Created by a.titov on 17.08.2026.
//

import Testing
@testable import StreamTestStudy

struct StreamSessionStateMachineTests {
    @Test func previewRequestsOnlyCameraPermission() {
        var machine = StreamSessionStateMachine()

        #expect(machine.handle(.startPreview) == [.requestCameraPermission])
        #expect(machine.state.phase == .requestingCameraPermission)
        #expect(machine.handle(.cameraPermissionResolved(granted: true)) == [.startPreview])
        #expect(machine.state.phase == .preparingPreview)
    }

    @Test func streamRequestsMicrophoneAfterPreviewIsReady() {
        var machine = makePreviewingMachine()

        #expect(machine.handle(.startStream) == [.requestMicrophonePermission])
        #expect(machine.state.phase == .requestingMicrophonePermission)
        #expect(machine.handle(.microphonePermissionResolved(granted: true)) == [.startPublishing(.microphone)])
        #expect(machine.state.phase == .connecting)
    }

    @Test func deniedMicrophonePublishesSilentAAC() {
        var machine = makePreviewingMachine()
        _ = machine.handle(.startStream)

        #expect(
            machine.handle(.microphonePermissionResolved(granted: false)) == [
                .startPublishing(.silence)
            ]
        )
        #expect(machine.state.microphoneState == .silentPermissionDenied)
    }

    @Test func stoppingBroadcastKeepsPreviewActive() {
        var machine = makeOnlineMachine()

        #expect(machine.handle(.stopStream) == [.stopPublishing])
        #expect(machine.state.phase == .stopping(.preview))
        #expect(machine.handle(.stopFinished).isEmpty)
        #expect(machine.state.phase == .previewing)
    }

    @Test func enteringBackgroundStopsAllCapture() {
        var machine = makeOnlineMachine()

        #expect(machine.handle(.enteredBackground) == [.stopEverything])
        #expect(machine.state.phase == .stopping(.idle(.enteredBackground)))
        _ = machine.handle(.stopFinished)
        #expect(machine.state.phase == .idle(.enteredBackground))
        #expect(machine.state.cameraCapabilities == nil)
    }

    @Test func backgroundDuringBroadcastStopUpgradesToFullTeardown() {
        var machine = makeOnlineMachine()

        _ = machine.handle(.stopStream)
        #expect(machine.handle(.enteredBackground) == [.stopEverything])
        #expect(machine.state.phase == .stopping(.idle(.enteredBackground)))
        #expect(machine.handle(.enteredBackground).isEmpty)
    }

    @Test func cameraSwitchIsAvailableDuringBroadcast() {
        var machine = makeOnlineMachine()

        #expect(machine.handle(.switchCamera) == [.switchCamera(.front)])
        _ = machine.handle(.cameraSwitched(.front))
        #expect(machine.state.cameraCapabilities?.activePosition == .front)
    }

    @Test func singleCameraDeviceDoesNotEmitSwitchCommand() {
        var machine = StreamSessionStateMachine()
        _ = machine.handle(.startPreview)
        _ = machine.handle(.cameraPermissionResolved(granted: true))
        _ = machine.handle(
            .previewStarted(
                CameraCapabilities(availablePositions: [.back], activePosition: .back)
            )
        )

        #expect(machine.handle(.switchCamera).isEmpty)
    }

    @Test func rotationDuringLiveBroadcastRequestsNewGeometry() {
        var machine = makeOnlineMachine()

        #expect(
            machine.handle(.orientationChanged(.landscapeLeft)) == [
                .reconfigureVideo(
                    OutputGeometry(
                        orientation: .landscapeLeft,
                        size: StreamProfile.standard.landscapeSize
                    )
                )
            ]
        )
    }

    @Test func retryableDisconnectUsesBoundedBackoff() {
        var machine = makeOnlineMachine()

        #expect(machine.handle(.connectionLost) == [.scheduleReconnect(attempt: 1, delay: .seconds(1))])
        #expect(machine.state.phase == .reconnecting)
        #expect(machine.state.reconnectAttempt == 1)
    }

    @Test func terminalBroadcastFailureStopsPublishingButKeepsPreview() {
        var machine = makeOnlineMachine()

        #expect(machine.handle(.operationFailed(.authenticationRejected)) == [.stopPublishing])
        #expect(machine.state.phase == .stopping(.preview))
        #expect(machine.state.failure == .authenticationRejected)

        _ = machine.handle(.stopFinished)
        #expect(machine.state.phase == .previewing)
        #expect(machine.state.failure == .authenticationRejected)
    }

    @Test func unavailableMicrophoneIsReflectedAfterPublishingStarts() {
        var machine = makePreviewingMachine()
        _ = machine.handle(.startStream)
        _ = machine.handle(.microphonePermissionResolved(granted: true))

        _ = machine.handle(.publishStarted(.silence))

        #expect(machine.state.phase == .online)
        #expect(machine.state.microphoneState == .silentUnavailable)
    }

    private func makePreviewingMachine() -> StreamSessionStateMachine {
        var machine = StreamSessionStateMachine()
        _ = machine.handle(.startPreview)
        _ = machine.handle(.cameraPermissionResolved(granted: true))
        _ = machine.handle(
            .previewStarted(
                CameraCapabilities(availablePositions: [.back, .front], activePosition: .back)
            )
        )
        return machine
    }

    private func makeOnlineMachine() -> StreamSessionStateMachine {
        var machine = makePreviewingMachine()
        _ = machine.handle(.startStream)
        _ = machine.handle(.microphonePermissionResolved(granted: true))
        _ = machine.handle(.publishStarted(.microphone))
        return machine
    }
}
