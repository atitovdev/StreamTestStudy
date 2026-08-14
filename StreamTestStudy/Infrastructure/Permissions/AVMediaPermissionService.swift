//
//  AVMediaPermissionService.swift
//  StreamTestStudy
//
//  Created by a.titov on 15.08.2026.
//

import AVFoundation

struct AVMediaPermissionService: MediaPermissionService {
    func cameraStatus() -> MediaPermissionStatus {
        Self.map(AVCaptureDevice.authorizationStatus(for: .video))
    }

    func requestCameraAccess() async -> MediaPermissionStatus {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        return granted ? .authorized : Self.map(AVCaptureDevice.authorizationStatus(for: .video))
    }

    func microphoneStatus() -> MediaPermissionStatus {
        Self.map(AVCaptureDevice.authorizationStatus(for: .audio))
    }

    func requestMicrophoneAccess() async -> MediaPermissionStatus {
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        return granted ? .authorized : Self.map(AVCaptureDevice.authorizationStatus(for: .audio))
    }

    private static func map(_ status: AVAuthorizationStatus) -> MediaPermissionStatus {
        switch status {
        case .notDetermined:
            .notDetermined
        case .authorized:
            .authorized
        case .denied:
            .denied
        case .restricted:
            .restricted
        @unknown default:
            .restricted
        }
    }
}
