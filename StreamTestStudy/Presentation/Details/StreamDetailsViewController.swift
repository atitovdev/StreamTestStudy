//
//  StreamDetailsViewController.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import UIKit

@MainActor
final class StreamDetailsViewController: UIViewController {
    private let viewModel: StreamDetailsViewModel
    private let statusLabel = UILabel()
    private let durationLabel = UILabel()
    private let rowsStack = UIStackView()
    private let emptyLabel = UILabel()
    private var renderedRowTitles: [String]?
    private var valueLabels: [UILabel] = []

    init(controller: StreamSessionController) {
        viewModel = StreamDetailsViewModel(controller: controller)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Stream details"
        view.backgroundColor = AppTheme.background
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) }
        )
        configureView()
        viewModel.onStateChange = { [weak self] state in self?.render(state) }
        viewModel.start()
    }

    private func configureView() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let contentStack = UIStackView()
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 18
        scrollView.addSubview(contentStack)

        let statusCaption = UILabel()
        statusCaption.text = "CURRENT SESSION"
        statusCaption.textColor = AppTheme.secondaryText
        statusCaption.font = .systemFont(ofSize: 12, weight: .semibold)

        statusLabel.textColor = .white
        statusLabel.font = .systemFont(ofSize: 22, weight: .bold)
        durationLabel.textColor = AppTheme.secondaryText
        durationLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: .medium)

        let sessionStack = UIStackView(arrangedSubviews: [statusCaption, statusLabel, durationLabel])
        sessionStack.axis = .vertical
        sessionStack.spacing = 5

        rowsStack.axis = .vertical
        rowsStack.spacing = 0
        rowsStack.backgroundColor = AppTheme.surface
        rowsStack.layer.cornerRadius = 18
        rowsStack.layer.cornerCurve = .continuous
        rowsStack.clipsToBounds = true

        emptyLabel.text = "Metrics are not available yet."
        emptyLabel.textColor = AppTheme.secondaryText
        emptyLabel.font = .systemFont(ofSize: 14)
        emptyLabel.textAlignment = .center
        emptyLabel.heightAnchor.constraint(equalToConstant: 70).isActive = true

        [sessionStack, rowsStack].forEach(contentStack.addArrangedSubview)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28)
        ])
    }

    private func render(_ state: StreamDetailsViewModel.State) {
        statusLabel.text = state.status.rawValue
        statusLabel.textColor = state.status == .online ? AppTheme.live : .white
        durationLabel.text = state.duration
        renderRows(state.rows)
    }

    private func renderRows(_ rows: [StreamDetailsViewModel.Row]) {
        let titles = rows.map(\.title)
        if renderedRowTitles != titles {
            rebuildRows(rows)
        }
        for (label, row) in zip(valueLabels, rows) {
            label.text = row.value
        }
    }

    private func rebuildRows(_ rows: [StreamDetailsViewModel.Row]) {
        rowsStack.arrangedSubviews.forEach {
            rowsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        renderedRowTitles = rows.map(\.title)
        valueLabels = []

        if rows.isEmpty {
            rowsStack.addArrangedSubview(emptyLabel)
            return
        }

        for (index, row) in rows.enumerated() {
            let (view, valueLabel) = makeRow(title: row.title)
            rowsStack.addArrangedSubview(view)
            valueLabels.append(valueLabel)
            if index < rows.count - 1 {
                rowsStack.addArrangedSubview(makeSeparator())
            }
        }
    }

    private func makeRow(title titleText: String) -> (UIView, UILabel) {
        let title = UILabel()
        title.text = titleText
        title.textColor = AppTheme.secondaryText
        title.font = .systemFont(ofSize: 14)

        let value = UILabel()
        value.textColor = .white
        value.font = .systemFont(ofSize: 14, weight: .semibold)
        value.textAlignment = .right
        value.numberOfLines = 2
        value.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [title, value])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 16

        let container = UIView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 13),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -13)
        ])
        return (container, value)
    }

    private func makeSeparator() -> UIView {
        let separator = UIView()
        separator.backgroundColor = AppTheme.separator
        separator.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale).isActive = true
        return separator
    }
}
