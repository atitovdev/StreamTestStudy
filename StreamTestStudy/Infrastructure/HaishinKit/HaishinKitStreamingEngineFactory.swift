//
//  HaishinKitStreamingEngineFactory.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

import HaishinKit
import RTMPHaishinKit

struct HaishinKitStreamingEngineFactory: StreamingEngineFactory {
    let previewTarget: HaishinKitPreviewTarget

    func makeEngine() async throws -> any StreamingEngine {
        await SessionBuilderFactory.shared.register(RTMPSessionFactory())
        return HaishinKitStreamingEngine(previewTarget: previewTarget)
    }
}
