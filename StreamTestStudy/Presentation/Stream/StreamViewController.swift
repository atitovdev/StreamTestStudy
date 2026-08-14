//
//  StreamViewController.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import UIKit

@MainActor
final class StreamViewController: UIViewController {
    private let viewModel: StreamViewModel
    private let controller: StreamSessionController
    private let previewView: UIView

    private let gradientView = UIView()
    private let gradientLayer = CAGradientLayer()
    private let placeholderStack = UIStackView()
    private let statusBadge = UIButton(type: .system)
    private let clockOverlayView = ClockOverlayView()
    private let controlCard = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let statusDetailLabel = UILabel()
    private let warningLabel = UILabel()
    private let primaryButton = UIButton(type: .system)
    private let stopPreviewButton = UIButton(type: .system)
    private let cameraButton = UIButton(type: .system)
    private let microphoneButton = UIButton(type: .system)
    private let detailsButton = UIButton(type: .system)
    private let editButton = UIBarButtonItem()
    private var cameraPermissionAlertPresented = false

    init(
        viewModel: StreamViewModel,
        controller: StreamSessionController,
        previewView: UIView
    ) {
        self.viewModel = viewModel
        self.controller = controller
        self.previewView = previewView
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "StreamTestStudy"
        view.backgroundColor = AppTheme.background
        configureNavigation()
        configurePreview()
        configureTopArea()
        configureControls()
        bindViewModel()
        viewModel.start()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        notifyCurrentOrientation()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        gradientLayer.frame = gradientView.bounds
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            self?.notifyCurrentOrientation()
        }
    }

    private func configureNavigation() {
        editButton.title = "Destination"
        editButton.image = UIImage(systemName: "slider.horizontal.3")
        editButton.primaryAction = UIAction { [weak self] _ in self?.viewModel.editDestinationTapped() }
        navigationItem.rightBarButtonItem = editButton
    }

    private func configurePreview() {
        previewView.translatesAutoresizingMaskIntoConstraints = false
        previewView.backgroundColor = .black
        view.addSubview(previewView)

        gradientView.translatesAutoresizingMaskIntoConstraints = false
        gradientView.isUserInteractionEnabled = false
        gradientLayer.colors = [
            UIColor.black.withAlphaComponent(0.52).cgColor,
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.72).cgColor
        ]
        gradientLayer.locations = [0, 0.46, 1]
        gradientView.layer.addSublayer(gradientLayer)
        view.addSubview(gradientView)

        let icon = UIImageView(image: UIImage(systemName: "video.slash.fill"))
        icon.tintColor = UIColor.white.withAlphaComponent(0.35)
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.heightAnchor.constraint(equalToConstant: 46).isActive = true

        let placeholderTitle = UILabel()
        placeholderTitle.text = "Camera preview is off"
        placeholderTitle.textColor = .white
        placeholderTitle.font = .systemFont(ofSize: 18, weight: .semibold)
        placeholderTitle.textAlignment = .center

        let subtitle = UILabel()
        subtitle.text = "Your camera starts only after you tap Start Preview."
        subtitle.textColor = AppTheme.secondaryText
        subtitle.font = .systemFont(ofSize: 14)
        subtitle.textAlignment = .center
        subtitle.numberOfLines = 0

        placeholderStack.translatesAutoresizingMaskIntoConstraints = false
        placeholderStack.axis = .vertical
        placeholderStack.alignment = .fill
        placeholderStack.spacing = 12
        placeholderStack.addArrangedSubview(icon)
        placeholderStack.addArrangedSubview(placeholderTitle)
        placeholderStack.addArrangedSubview(subtitle)
        view.addSubview(placeholderStack)

        NSLayoutConstraint.activate([
            previewView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            previewView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            previewView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            previewView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            gradientView.topAnchor.constraint(equalTo: previewView.topAnchor),
            gradientView.leadingAnchor.constraint(equalTo: previewView.leadingAnchor),
            gradientView.trailingAnchor.constraint(equalTo: previewView.trailingAnchor),
            gradientView.bottomAnchor.constraint(equalTo: previewView.bottomAnchor),
            placeholderStack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            placeholderStack.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -34),
            placeholderStack.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -64)
        ])
    }

    private func configureTopArea() {
        var statusConfiguration = UIButton.Configuration.filled()
        statusConfiguration.title = "Offline"
        statusConfiguration.image = UIImage(systemName: "circle.fill")
        statusConfiguration.imagePadding = 8
        statusConfiguration.cornerStyle = .capsule
        statusConfiguration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.48)
        statusConfiguration.baseForegroundColor = AppTheme.secondaryText
        statusConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 13, bottom: 9, trailing: 13)
        statusBadge.configuration = statusConfiguration
        statusBadge.translatesAutoresizingMaskIntoConstraints = false
        statusBadge.isUserInteractionEnabled = false
        statusBadge.accessibilityTraits = .staticText
        view.addSubview(statusBadge)

        view.addSubview(clockOverlayView)
        NSLayoutConstraint.activate([
            statusBadge.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 14),
            statusBadge.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            clockOverlayView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 14),
            clockOverlayView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16)
        ])
    }

    private func configureControls() {
        controlCard.translatesAutoresizingMaskIntoConstraints = false
        controlCard.layer.cornerRadius = 24
        controlCard.layer.cornerCurve = .continuous
        controlCard.clipsToBounds = true
        view.addSubview(controlCard)

        let titleLabel = UILabel()
        titleLabel.text = "Broadcast studio"
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 17, weight: .bold)

        statusDetailLabel.textColor = AppTheme.secondaryText
        statusDetailLabel.font = .systemFont(ofSize: 13)

        let headingStack = UIStackView(arrangedSubviews: [titleLabel, statusDetailLabel])
        headingStack.axis = .vertical
        headingStack.spacing = 3

        warningLabel.font = .systemFont(ofSize: 13, weight: .medium)
        warningLabel.textColor = AppTheme.warning
        warningLabel.numberOfLines = 0
        warningLabel.isHidden = true

        configureRoundButton(detailsButton, symbol: "info.circle.fill")
        detailsButton.accessibilityLabel = "Open stream details"
        detailsButton.addAction(UIAction { [weak self] _ in self?.showDetails() }, for: .touchUpInside)

        configureRoundButton(cameraButton, symbol: "arrow.triangle.2.circlepath.camera")
        cameraButton.accessibilityLabel = "Switch camera"
        cameraButton.addAction(UIAction { [weak self] _ in self?.viewModel.cameraSwitchTapped() }, for: .touchUpInside)

        configureRoundButton(microphoneButton, symbol: "mic.fill")
        microphoneButton.accessibilityLabel = "Mute microphone"
        microphoneButton.addAction(UIAction { [weak self] _ in self?.viewModel.microphoneTapped() }, for: .touchUpInside)

        var primaryConfiguration = UIButton.Configuration.filled()
        primaryConfiguration.cornerStyle = .large
        primaryConfiguration.imagePadding = 8
        primaryConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
        primaryButton.configuration = primaryConfiguration
        primaryButton.isEnabled = false
        primaryButton.alpha = 0.55
        primaryButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .bold)
        primaryButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        primaryButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        primaryButton.addAction(UIAction { [weak self] _ in self?.viewModel.primaryTapped() }, for: .touchUpInside)

        configureRoundButton(stopPreviewButton, symbol: "video.slash.fill")
        stopPreviewButton.accessibilityLabel = "Stop preview"
        stopPreviewButton.addAction(UIAction { [weak self] _ in self?.viewModel.stopPreviewTapped() }, for: .touchUpInside)

        let actions = UIStackView(
            arrangedSubviews: [detailsButton, microphoneButton, cameraButton, stopPreviewButton, primaryButton]
        )
        actions.axis = .horizontal
        actions.alignment = .center
        actions.spacing = 8

        let stack = UIStackView(arrangedSubviews: [headingStack, warningLabel, actions])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 14
        controlCard.contentView.addSubview(stack)

        let preferredCardWidth = controlCard.widthAnchor.constraint(
            equalTo: view.safeAreaLayoutGuide.widthAnchor,
            constant: -24
        )
        preferredCardWidth.priority = UILayoutPriority(999)
        let preferredMaximumCardWidth = controlCard.widthAnchor.constraint(equalToConstant: 520)
        preferredMaximumCardWidth.priority = UILayoutPriority(998)

        NSLayoutConstraint.activate([
            controlCard.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            controlCard.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            controlCard.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            controlCard.widthAnchor.constraint(lessThanOrEqualToConstant: 520),
            preferredCardWidth,
            preferredMaximumCardWidth,
            controlCard.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: controlCard.contentView.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: controlCard.contentView.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: controlCard.contentView.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: controlCard.contentView.bottomAnchor, constant: -14),
            actions.heightAnchor.constraint(greaterThanOrEqualToConstant: 48)
        ])
    }

    private func configureRoundButton(_ button: UIButton, symbol: String) {
        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(systemName: symbol)
        configuration.cornerStyle = .large
        configuration.baseBackgroundColor = UIColor.white.withAlphaComponent(0.12)
        configuration.baseForegroundColor = .white
        button.configuration = configuration
        let width = button.widthAnchor.constraint(equalToConstant: 44)
        width.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            width,
            button.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    private func bindViewModel() {
        viewModel.onStateChange = { [weak self] state in
            self?.render(state)
        }
    }

    private func render(_ state: StreamViewModel.State) {
        previewView.isHidden = !state.previewIsVisible
        placeholderStack.isHidden = state.previewIsVisible
        statusDetailLabel.text = state.statusDetail
        warningLabel.text = state.warningMessage
        warningLabel.isHidden = state.warningMessage == nil
        stopPreviewButton.isHidden = !state.stopPreviewVisible
        cameraButton.isHidden = !state.cameraSwitchVisible
        cameraButton.isEnabled = state.cameraSwitchEnabled
        cameraButton.alpha = state.cameraSwitchEnabled ? 1 : 0.45
        microphoneButton.isHidden = !state.microphoneVisible
        microphoneButton.isEnabled = state.microphoneEnabled
        microphoneButton.alpha = state.microphoneEnabled ? 1 : 0.45
        microphoneButton.configuration?.image = UIImage(
            systemName: state.microphoneMuted ? "mic.slash.fill" : "mic.fill"
        )
        microphoneButton.accessibilityLabel = state.microphoneMuted ? "Unmute microphone" : "Mute microphone"
        editButton.isEnabled = state.editDestinationEnabled

        primaryButton.configuration?.title = state.primaryButton.title
        primaryButton.configuration?.image = UIImage(systemName: state.primaryButton.symbol)
        primaryButton.configuration?.baseBackgroundColor = state.primaryButton.isDestructive
            ? AppTheme.live
            : AppTheme.accent
        primaryButton.configuration?.baseForegroundColor = .white
        primaryButton.isEnabled = state.primaryButton.isEnabled
        primaryButton.alpha = state.primaryButton.isEnabled ? 1 : 0.55

        let statusColor: UIColor
        switch state.status {
        case .offline: statusColor = AppTheme.secondaryText
        case .connecting, .reconnecting: statusColor = AppTheme.warning
        case .online: statusColor = AppTheme.live
        case .error: statusColor = AppTheme.live
        }
        let statusTitle = state.status == .online || state.status == .reconnecting
            ? "\(state.status.rawValue)  \(state.durationText)"
            : state.status.rawValue
        statusBadge.configuration?.title = statusTitle
        statusBadge.configuration?.baseForegroundColor = statusColor
        clockOverlayView.setText(state.clockText)

        if state.failure == nil {
            cameraPermissionAlertPresented = false
        } else if state.failure == .cameraPermissionDenied, !cameraPermissionAlertPresented {
            cameraPermissionAlertPresented = true
            presentCameraPermissionAlert()
        }
    }

    private func presentCameraPermissionAlert() {
        let alert = UIAlertController(
            title: "Camera access is off",
            message: StreamFailure.cameraPermissionDenied.userMessage,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        })
        present(alert, animated: true)
    }

    private func showDetails() {
        let details = StreamDetailsViewController(controller: controller)
        let navigation = UINavigationController(rootViewController: details)
        navigation.modalPresentationStyle = .pageSheet
        if let sheet = navigation.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 24
        }
        present(navigation, animated: true)
    }

    private func notifyCurrentOrientation() {
        guard let orientation = view.window?.windowScene?.interfaceOrientation else { return }
        let videoOrientation: VideoOrientation
        switch orientation {
        case .landscapeLeft: videoOrientation = .landscapeLeft
        case .landscapeRight: videoOrientation = .landscapeRight
        default: videoOrientation = .portrait
        }
        viewModel.orientationChanged(videoOrientation)
    }
}
