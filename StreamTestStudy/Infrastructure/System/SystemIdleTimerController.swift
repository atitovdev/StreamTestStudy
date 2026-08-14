//
//  SystemIdleTimerController.swift
//  StreamTestStudy
//
//  Created by a.titov on 15.08.2026.
//

import UIKit

struct SystemIdleTimerController: IdleTimerControlling {
    func setIdleTimerDisabled(_ isDisabled: Bool) async {
        await MainActor.run {
            UIApplication.shared.isIdleTimerDisabled = isDisabled
        }
    }
}
