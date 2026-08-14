//
//  ConfigurationViewController.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import UIKit

@MainActor
final class ConfigurationViewController: UIViewController, UITextFieldDelegate {
    private let viewModel: ConfigurationViewModel

    private let endpointField = UITextField()
    private let keyField = UITextField()
    private let endpointErrorLabel = UILabel()
    private let keyErrorLabel = UILabel()
    private let generalErrorLabel = UILabel()
    private let continueButton = UIButton(type: .system)

    init(viewModel: ConfigurationViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "StreamTestStudy"
        navigationItem.largeTitleDisplayMode = .never
        configureView()
        configureKeyboardDismissal()
        bindViewModel()
        viewModel.start()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        view.endEditing(true)
        return true
    }

    private func configureView() {
        view.backgroundColor = AppTheme.background
        let scrollView = UIScrollView()
        let contentStack = UIStackView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .interactive
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 14

        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 28),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 24),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -24),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -32)
        ])

        let icon = UIImageView(image: UIImage(systemName: "dot.radiowaves.left.and.right"))
        icon.tintColor = AppTheme.accent
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.heightAnchor.constraint(equalToConstant: 52).isActive = true

        let heading = makeLabel(
            text: "Set your destination",
            font: .systemFont(ofSize: 30, weight: .bold),
            color: .white
        )
        heading.textAlignment = .center

        let intro = makeLabel(
            text: "Connect an RTMP destination once, then start a camera preview when you’re ready.",
            font: .systemFont(ofSize: 16),
            color: AppTheme.secondaryText
        )
        intro.textAlignment = .center

        configureField(
            endpointField,
            placeholder: "rtmp://live.twitch.tv/app",
            contentType: .URL,
            secure: false
        )
        endpointField.keyboardType = .URL
        endpointField.autocapitalizationType = .none
        endpointField.addAction(UIAction { [weak self] _ in
            self?.viewModel.updateEndpoint(self?.endpointField.text ?? "")
        }, for: .editingChanged)

        configureField(
            keyField,
            placeholder: "Stream key",
            contentType: .password,
            secure: true
        )
        keyField.autocapitalizationType = .none
        keyField.addAction(UIAction { [weak self] _ in
            self?.viewModel.updateStreamKey(self?.keyField.text ?? "")
        }, for: .editingChanged)
        addPasswordRevealButton()

        configureErrorLabel(endpointErrorLabel)
        configureErrorLabel(keyErrorLabel)
        configureErrorLabel(generalErrorLabel)

        var buttonConfiguration = UIButton.Configuration.filled()
        buttonConfiguration.title = "Continue to studio"
        buttonConfiguration.image = UIImage(systemName: "arrow.right")
        buttonConfiguration.imagePlacement = .trailing
        buttonConfiguration.imagePadding = 10
        buttonConfiguration.cornerStyle = .large
        buttonConfiguration.baseBackgroundColor = AppTheme.accent
        buttonConfiguration.baseForegroundColor = .white
        buttonConfiguration.contentInsets = NSDirectionalEdgeInsets(top: 15, leading: 18, bottom: 15, trailing: 18)
        continueButton.configuration = buttonConfiguration
        continueButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        continueButton.addAction(UIAction { [weak self] _ in
            self?.view.endEditing(true)
            self?.viewModel.submit()
        }, for: .touchUpInside)

        let endpointGroup = makeFieldGroup(title: "STREAM SERVER", field: endpointField, error: endpointErrorLabel)
        let keyGroup = makeFieldGroup(title: "STREAM KEY", field: keyField, error: keyErrorLabel)

        [icon, heading, intro, spacer(10), endpointGroup, keyGroup, generalErrorLabel,
         spacer(2), continueButton].forEach(contentStack.addArrangedSubview)
    }

    private func configureKeyboardDismissal() {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    private func bindViewModel() {
        viewModel.onStateChange = { [weak self] state in
            guard let self else { return }
            if !endpointField.isFirstResponder { endpointField.text = state.endpoint }
            if !keyField.isFirstResponder { keyField.text = state.streamKey }
            endpointErrorLabel.text = state.endpointError
            endpointErrorLabel.isHidden = state.endpointError == nil
            keyErrorLabel.text = state.streamKeyError
            keyErrorLabel.isHidden = state.streamKeyError == nil
            generalErrorLabel.text = state.generalError
            generalErrorLabel.isHidden = state.generalError == nil
            continueButton.isEnabled = state.canSubmit
            continueButton.alpha = state.canSubmit ? 1 : 0.55
            continueButton.configuration?.showsActivityIndicator = state.isSaving
        }
    }

    private func configureField(
        _ field: UITextField,
        placeholder: String,
        contentType: UITextContentType?,
        secure: Bool
    ) {
        field.translatesAutoresizingMaskIntoConstraints = false
        field.heightAnchor.constraint(equalToConstant: 54).isActive = true
        field.backgroundColor = AppTheme.elevatedSurface
        field.layer.cornerRadius = 14
        field.textColor = .white
        field.tintColor = AppTheme.accent
        field.font = .systemFont(ofSize: 16)
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.35)]
        )
        field.textContentType = contentType
        field.isSecureTextEntry = secure
        field.returnKeyType = .done
        field.autocorrectionType = .no
        field.clearButtonMode = secure ? .never : .whileEditing
        field.delegate = self
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 16, height: 1))
        field.leftViewMode = .always
        field.rightViewMode = .always
    }

    private func addPasswordRevealButton() {
        let button = UIButton(type: .system)
        let symbolConfiguration = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        button.frame = CGRect(x: 0, y: 5, width: 44, height: 44)
        button.tintColor = AppTheme.secondaryText
        button.setImage(UIImage(systemName: "eye", withConfiguration: symbolConfiguration), for: .normal)
        button.addAction(UIAction { [weak self, weak button] _ in
            guard let self else { return }
            keyField.isSecureTextEntry.toggle()
            button?.setImage(
                UIImage(
                    systemName: keyField.isSecureTextEntry ? "eye" : "eye.slash",
                    withConfiguration: symbolConfiguration
                ),
                for: .normal
            )
        }, for: .touchUpInside)

        let container = UIView(frame: CGRect(x: 0, y: 0, width: 54, height: 54))
        container.addSubview(button)
        keyField.rightView = container
    }

    private func makeFieldGroup(title: String, field: UIView, error: UILabel) -> UIView {
        let titleLabel = makeLabel(
            text: title,
            font: .systemFont(ofSize: 12, weight: .semibold),
            color: AppTheme.secondaryText
        )
        let stack = UIStackView(arrangedSubviews: [titleLabel, field, error])
        stack.axis = .vertical
        stack.spacing = 7
        return stack
    }

    private func configureErrorLabel(_ label: UILabel) {
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = AppTheme.live
        label.numberOfLines = 0
        label.isHidden = true
    }

    private func makeLabel(text: String, font: UIFont, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    private func spacer(_ height: CGFloat) -> UIView {
        let view = UIView()
        view.heightAnchor.constraint(equalToConstant: height).isActive = true
        return view
    }
}
