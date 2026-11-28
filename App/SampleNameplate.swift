import UIKit

/// Generates a realistic commercial HVAC nameplate JPEG for simulator and judge testing when a
/// physical camera or nameplate photo is not at hand.
enum SampleNameplate {
    static func makeJPEG() -> Data? {
        let size = CGSize(width: 960, height: 600)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            UIColor(white: 0.91, alpha: 1.0).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let plateRect = CGRect(x: 36, y: 36, width: size.width - 72, height: size.height - 72)
            UIColor(white: 0.14, alpha: 1.0).setStroke()
            let border = UIBezierPath(roundedRect: plateRect, cornerRadius: 12)
            border.lineWidth = 6
            border.stroke()

            let headerRect = CGRect(x: 36, y: 36, width: size.width - 72, height: 84)
            UIColor(red: 0.08, green: 0.24, blue: 0.45, alpha: 1.0).setFill()
            ctx.fill(headerRect)

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 34),
                .foregroundColor: UIColor.white,
            ]
            NSString(string: "CARRIER COMMERCIAL HVAC  |  ROOFTOP UNIT")
                .draw(at: CGPoint(x: 64, y: 58), withAttributes: titleAttrs)

            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 25, weight: .semibold),
                .foregroundColor: UIColor(white: 0.1, alpha: 1.0),
            ]
            let lines = [
                "MODEL NO:   48TCED12A2A5A0A0A0",
                "SERIAL NO:  3421G81942",
                "COOLING:    10.0 TONS  (120,000 BTU/HR)",
                "HEATING:    180,000 BTU/HR GAS",
                "VOLTAGE:    460V  3-PH  60HZ",
                "MCA / MOP:  28.4 A  /  35 A",
                "REFRIG:     R-410A  14.5 LBS",
                "MFG DATE:   08/2021   UNIT TAG: RTU-2",
            ]
            for (index, line) in lines.enumerated() {
                NSString(string: line).draw(
                    at: CGPoint(x: 64, y: 150 + CGFloat(index) * 46),
                    withAttributes: labelAttrs
                )
            }
        }
        return image.jpegData(compressionQuality: 0.88)
    }
}
