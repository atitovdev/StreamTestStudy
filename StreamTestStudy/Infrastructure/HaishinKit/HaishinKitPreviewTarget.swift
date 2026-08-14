//
//  HaishinKitPreviewTarget.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

import AVFoundation
import HaishinKit
import UIKit

@MainActor
final class HaishinKitPreviewTarget {
    let view: MTHKView

    init() {
        let view = MTHKView(frame: .zero)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        view.videoTrackId = 0
        self.view = view
    }

    func setMirrored(_ isMirrored: Bool) {
        view.transform = isMirrored ? CGAffineTransform(scaleX: -1, y: 1) : .identity
    }
}
