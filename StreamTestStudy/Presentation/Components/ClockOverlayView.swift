//
//  ClockOverlayView.swift
//  StreamTestStudy
//
//  Created by a.titov on 17.08.2026.
//

import UIKit

final class ClockOverlayView: UIView {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.56)
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        isHidden = true

        label.translatesAutoresizingMaskIntoConstraints = false
        label.textColor = .white
        label.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func setText(_ text: String?) {
        label.text = text
        isHidden = text == nil
    }
}
