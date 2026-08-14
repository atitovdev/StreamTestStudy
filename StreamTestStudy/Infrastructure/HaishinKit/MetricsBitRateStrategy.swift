//
//  MetricsBitRateStrategy.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

import HaishinKit

actor MetricsBitRateStrategy: StreamBitRateStrategy {
    let mamimumVideoBitRate: Int
    let mamimumAudioBitRate: Int

    private(set) var currentOutgoingBitrate: Int?

    init(videoBitrate: Int, audioBitrate: Int) {
        mamimumVideoBitRate = videoBitrate
        mamimumAudioBitRate = audioBitrate
    }

    func adjustBitrate(_ event: NetworkMonitorEvent, stream: some StreamConvertible) async {
        switch event {
        case .status(let report), .publishInsufficientBWOccured(let report):
            currentOutgoingBitrate = report.currentBytesOutPerSecond > 0
                ? report.currentBytesOutPerSecond * 8
                : nil
        case .reset:
            currentOutgoingBitrate = nil
        }
    }
}
