//
//  AppContainer.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import Foundation

struct AppContainer {
    let configurationRepository: any StreamConfigurationRepository
    let permissionService: any MediaPermissionService
    let idleTimerController: any IdleTimerControlling

    static func live() -> AppContainer {
        AppContainer(
            configurationRepository: DefaultStreamConfigurationRepository(),
            permissionService: AVMediaPermissionService(),
            idleTimerController: SystemIdleTimerController()
        )
    }
}
