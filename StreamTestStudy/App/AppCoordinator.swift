//
//  AppCoordinator.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import UIKit

@MainActor
final class AppCoordinator {
    let navigationController: UINavigationController

    private let container: AppContainer
    private var sessionController: StreamSessionController?

    init(container: AppContainer) {
        self.container = container
        navigationController = UINavigationController()
        navigationController.navigationBar.prefersLargeTitles = false
    }

    func start() {
        showConfiguration(animated: false)
    }

    func sceneDidEnterBackground() {
        let controller = sessionController
        Task { await controller?.send(.enteredBackground) }
    }

    private func showConfiguration(animated: Bool) {
        let viewModel = ConfigurationViewModel(repository: container.configurationRepository)
        viewModel.onDestinationSaved = { [weak self] destination in
            self?.showStudio(destination: destination)
        }
        let viewController = ConfigurationViewController(viewModel: viewModel)
        navigationController.setViewControllers([viewController], animated: animated)
    }

    private func showStudio(destination: StreamDestination) {
        let previewTarget = HaishinKitPreviewTarget()
        let controller = StreamSessionController(
            destination: destination,
            permissionService: container.permissionService,
            engineFactory: HaishinKitStreamingEngineFactory(previewTarget: previewTarget),
            idleTimerController: container.idleTimerController
        )
        sessionController = controller

        let viewModel = StreamViewModel(controller: controller)
        viewModel.onEditDestination = { [weak self] in
            guard let self else { return }
            let controller = self.sessionController
            self.sessionController = nil
            Task {
                await controller?.shutdown()
                self.showConfiguration(animated: true)
            }
        }

        let viewController = StreamViewController(
            viewModel: viewModel,
            controller: controller,
            previewView: previewTarget.view
        )
        navigationController.setViewControllers([viewController], animated: true)
    }
}
