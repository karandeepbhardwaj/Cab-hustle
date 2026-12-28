import CoreGraphics
import Vision

/// Reads fares off a screenshot of a ride app, entirely on the phone.
enum ScreenshotReader {
    /// A line of text and where it sits. Zero is the top left, one the bottom right.
    struct Line: Equatable {
        let text: String
        let box: CGRect
    }

    static func quotes(in image: CGImage, from provider: Provider) async throws -> [Quote] {
        let lines = try await Task.detached(priority: .userInitiated) { try recognize(image) }.value
        return PageReading(rides: rides(in: lines), signIn: false, challenge: false, unavailable: false)
            .quotes(from: provider)
    }

    static func recognize(_ image: CGImage) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US", "fr-FR"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox // Vision counts from the bottom.
            return Line(text: text, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
        }
    }

    /// Pairs each ride name with the price on its row.
    static func rides(in lines: [Line]) -> [PageReading.Ride] {
        let rows = lines.compactMap { line -> (name: String, y: CGFloat)? in
            let name = line.text.replacing(price, with: "").trimmingCharacters(in: .whitespaces)
            return isRideName(name) ? (name, line.box.midY) : nil
        }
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
