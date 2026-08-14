//
//  ClockArtworkRenderer.swift
//  StreamTestStudy
//
//  Created by a.titov on 16.08.2026.
//

import UIKit

@MainActor
enum ClockArtworkRenderer {
    static func makeImage(
        text: String,
        outputSize: VideoSize
    ) -> CGImage? {
        let shortSide = CGFloat(min(outputSize.width, outputSize.height))
        let fontSize = max(22, min(42, shortSide * 0.035))
        let font = UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let horizontalPadding = max(12, shortSide * 0.018)
        let verticalPadding = max(7, shortSide * 0.009)
        let canvasSize = CGSize(
            width: ceil(textSize.width + horizontalPadding * 2),
            height: ceil(textSize.height + verticalPadding * 2)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        let image = renderer.image { context in
            let rect = CGRect(origin: .zero, size: canvasSize)
            let radius = max(10, shortSide * 0.012)
            UIColor.black.withAlphaComponent(0.56).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: radius).fill()
            let point = CGPoint(x: horizontalPadding, y: verticalPadding)
            (text as NSString).draw(at: point, withAttributes: attributes)
            context.cgContext.setShouldAntialias(true)
        }
        return image.cgImage
    }
}
