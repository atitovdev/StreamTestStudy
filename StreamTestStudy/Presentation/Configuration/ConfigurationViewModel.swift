//
//  ConfigurationViewModel.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import Foundation

@MainActor
final class ConfigurationViewModel {
    struct State {
        var endpoint = "rtmp://live.twitch.tv/app"
        var streamKey = ""
        var endpointError: String?
        var streamKeyError: String?
        var generalError: String?
        var isLoading = true
        var isSaving = false

        var canSubmit: Bool {
            !isLoading && !isSaving
        }
    }

    var onStateChange: ((State) -> Void)?
    var onDestinationSaved: ((StreamDestination) -> Void)?

    private let repository: any StreamConfigurationRepository
    private(set) var state = State() {
        didSet { onStateChange?(state) }
    }

    init(repository: any StreamConfigurationRepository) {
        self.repository = repository
    }

    func start() {
        onStateChange?(state)
        Task {
            do {
                if let destination = try await repository.load() {
                    state.endpoint = destination.endpoint.absoluteString
                    destination.streamKey.use { state.streamKey = $0 }
                }
            } catch {
                state.generalError = "Saved destination could not be loaded. You can enter it again."
            }
            state.isLoading = false
        }
    }

    func updateEndpoint(_ value: String) {
        state.endpoint = value
        state.endpointError = nil
        state.generalError = nil
    }

    func updateStreamKey(_ value: String) {
        state.streamKey = value
        state.streamKeyError = nil
        state.generalError = nil
    }

    func submit() {
        let validation = StreamConfigurationValidator.validate(
            endpoint: state.endpoint,
            streamKey: state.streamKey
        )
        state.endpointError = validation.errors[.endpoint]
        state.streamKeyError = validation.errors[.streamKey]
        state.generalError = nil
        guard let destination = validation.destination else { return }

        state.isSaving = true
        Task {
            do {
                try await repository.save(destination)
                state.isSaving = false
                onDestinationSaved?(destination)
            } catch {
                state.isSaving = false
                state.generalError = "The destination could not be saved securely. Please try again."
            }
        }
    }
}
