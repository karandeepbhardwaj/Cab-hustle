import CoreGraphics
import CoreVideo
import Vision

/// Reads fares off a screenshot of a ride app, entirely on the phone.
enum ScreenshotReader {
    /// A line of text and where it sits. Zero is the top left, one the bottom right.
    struct Line: Equatable {
        let text: String
        let box: CGRect
    }

    static func quotes(in image: CGImage, from provider: Provider) async throws -> [Quote] {
        let rides = try await Task.detached(priority: .userInitiated) { try readRides(in: image) }.value
        return PageReading(rides: rides, signIn: false, challenge: false, unavailable: false)
            .quotes(from: provider)
    }

    private static func readRides(in image: CGImage) throws -> [PageReading.Ride] {
        var lines = try recognize(image)
        let priced = Set(rides(in: lines).map(\.name))
        // Now and then a price is garbled in the full screen but reads fine up close.
        for row in rows(in: lines) where !priced.contains(row.name) {
            if let text = try priceUpClose(in: image, y: row.y) {
                lines.append(Line(text: text, box: CGRect(x: 0.75, y: row.y - 0.01, width: 0.2, height: 0.02)))
            }
        }
        return rides(in: lines)
    }

    private static func priceUpClose(in image: CGImage, y: CGFloat) throws -> String? {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let strip = CGRect(x: width * 0.55, y: (y - 0.022) * height, width: width * 0.45, height: height * 0.044)
        guard let crop = image.cropping(to: strip.integral) else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: crop).perform([request])
        return (request.results ?? []).lazy
            .flatMap { $0.topCandidates(5) }
            .compactMap { priceText(in: $0.string) }
            .first
    }

    static func recognize(_ image: CGImage, level: VNRequestTextRecognitionLevel = .accurate) throws -> [Line] {
        try recognize(with: VNImageRequestHandler(cgImage: image), level: level)
    }

    /// A frame from the screen recording. It's read in place, without a copy, to stay inside the recorder's memory limit.
    static func recognize(_ frame: CVPixelBuffer, level: VNRequestTextRecognitionLevel) throws -> [Line] {
        try recognize(with: VNImageRequestHandler(cvPixelBuffer: frame), level: level)
    }

    private static func recognize(with handler: VNImageRequestHandler, level: VNRequestTextRecognitionLevel) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US", "fr-FR"]
        try handler.perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox // Vision counts from the bottom.
            return Line(text: text, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
        }
    }

    /// Pairs each ride name with the price on its row.
    static func rides(in lines: [Line]) -> [PageReading.Ride] {
        let rows = rows(in: lines)
        func row(near line: Line) -> Int? {
            let nearest = rows.indices.min { abs(rows[$0].y - line.box.midY) < abs(rows[$1].y - line.box.midY) }
            // About a row's height. Anything further off belongs to something else on screen.
            return nearest.flatMap { abs(rows[$0].y - line.box.midY) <= 0.045 ? $0 : nil }
        }

        var prices: [Int: String] = [:]
        var etas: [Int: Int] = [:]
        for line in lines {
            guard let index = row(near: line) else { continue }
            if let found = priceText(in: line.text), !isPromotion(line.text) {
                // A promo shows the old price next to the new one, and you pay the lower.
                if let fare = Fare(parsing: found),
                   fare.cents < prices[index].flatMap(Fare.init(parsing:))?.cents ?? .max {
                    prices[index] = found
                }
            }
            if etas[index] == nil, let match = line.text.firstMatch(of: /(\d{1,2})\s?min/) {
                etas[index] = Int(match.1)
            }
        }
        return rows.indices.compactMap { index in
            prices[index].map { PageReading.Ride(name: rows[index].name, price: $0, eta: etas[index]) }
        }
    }

    private static func rows(in lines: [Line]) -> [(name: String, y: CGFloat)] {
        lines.compactMap { line in
            let name = line.text.replacing(price, with: "").trimmingCharacters(in: .whitespaces)
            return isRideName(name) ? (name, line.box.midY) : nil
        }
    }

    private static var price: Regex<Substring> {
        /(?:CA|C)?\s?\$\s?\d{1,4}(?:[.,]\d{2})?|\d{1,4}[.,]\d{2}\s?\$/
    }

    private static func priceText(in text: String) -> String? {
        if let match = text.firstMatch(of: price) {
            return match.0.trimmingCharacters(in: .whitespaces)
        }
        // Text recognition sometimes reads "$" as "S" or drops it. Only trust a lone two-digit fare then:
        // with three digits, the first could be a misread dollar sign.
        return text.wholeMatch(of: /\s*[Ss]?\s?(\d{2}[.,]\d{2})\s*/).map { "$\($0.1)" }
    }

    private static func isPromotion(_ text: String) -> Bool {
        text.firstMatch(of: /(?i)\boff\b|\byou save\b|\bcash\b|\bcredit|\brabais\b/) != nil
    }

    private static func isRideName(_ text: String) -> Bool {
        guard text.count < 36, RideCategory(rideName: text) != nil else { return false }
        return text.firstMatch(of: /(?i)^(uber|lyft|comfort|confort|extra comfort|black|premier|green|electric|pet|share|partag|wait|attend|priorit|xl|standard)/) != nil
    }
}
