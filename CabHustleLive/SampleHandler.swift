import os
import ReplayKit
import UserNotifications

/// Reads the screen while you flip between Uber and Lyft. Frames are looked at in memory and never saved or sent.
/// iOS ends this process if it goes over roughly 50 MB, so it reads one frame at a time, in place.
final class SampleHandler: RPBroadcastSampleHandler {
    private static let interval: TimeInterval = 1
    private static let longestSession: TimeInterval = 30 * 60
    private static let memoryFloor = 8 * 1024 * 1024

    private let store = LiveStore()
    private var tracker = LiveTracker()
    private var session: LiveStore.Session?
    private var startedAt = Date.now
    private var lastLook = Date.distantPast
    private var lastFingerprint: [UInt8] = []
    private var lastLines: [ScreenshotReader.Line] = []
    private var isStopping = false
    /// Everything above is only touched on this queue.
    private let queue = DispatchQueue(label: "cabhustle.live")
    private var timer: DispatchSourceTimer?

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        queue.sync {
            startedAt = .now
            session = store.session
            publish()
        }
        startTimer()
    }

    override func broadcastPaused() { queue.sync { stopTimer() } }
    override func broadcastResumed() { startTimer() }
    override func broadcastFinished() { queue.sync { stopTimer() } }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video, let frame = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        queue.sync {
            guard Date.now.timeIntervalSince(lastLook) >= Self.interval else { return }
            step(frame)
        }
    }

    /// A still screen may send no frames at all, so the last one is looked at again.
    private func startTimer() {
        queue.sync {
            stopTimer()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 1.5, repeating: 1.5)
            timer.setEventHandler { [weak self] in
                guard let self, Date.now.timeIntervalSince(lastLook) >= 1.4 else { return }
                step(nil)
            }
            timer.resume()
            self.timer = timer
        }
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private func step(_ frame: CVPixelBuffer?) {
        guard !isStopping else { return }
        lastLook = .now
        guard let current = store.session, Date.now.timeIntervalSince(startedAt) < Self.longestSession else {
            return stop()
        }
        if current != session { // A new trip was started without stopping the recording.
            session = current
            tracker = LiveTracker()
            startedAt = .now
            lastLines = []
            lastFingerprint = []
        }
        if let frame { autoreleasepool { read(frame) } }
        report()
        publish()
    }

    private func read(_ frame: CVPixelBuffer) {
        let fingerprint = Self.fingerprint(of: frame)
        // An unchanged screen still counts as a second reading, but needn't be read again.
        guard fingerprint != lastFingerprint else { return }
        guard os_proc_available_memory() > Self.memoryFloor else {
            lastLines = []
            return
        }
        lastLines = (try? ScreenshotReader.recognize(frame, level: .fast)) ?? []
        lastFingerprint = fingerprint
    }

    private func report() {
        guard let event = tracker.ingest(lastLines) else { return }
        // One identifier, so a newer verdict replaces the old one.
        let request = UNNotificationRequest(identifier: "live", content: LiveNotice.content(for: event), trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func publish() {
        store.snapshot = LiveStore.Snapshot(quotes: tracker.quotes, history: tracker.history, heartbeat: .now)
    }

    private func stop() {
        guard !isStopping else { return }
        isStopping = true
        stopTimer()
        // Not from our own queue: finishing can call `broadcastFinished`, which waits for it.
        DispatchQueue.main.async { [self] in
            finishBroadcastWithError(NSError(domain: "CabHustle", code: 0, userInfo: [
                NSLocalizedDescriptionKey: "Cab Hustle finished comparing.",
            ]))
        }
    }

    /// Brightness at a grid of points: enough to tell whether anything on screen moved.
    private static func fingerprint(of frame: CVPixelBuffer) -> [UInt8] {
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
        let isPlanar = CVPixelBufferIsPlanar(frame)
        guard let base = isPlanar ? CVPixelBufferGetBaseAddressOfPlane(frame, 0) : CVPixelBufferGetBaseAddress(frame) else { return [] }
        let rowBytes = isPlanar ? CVPixelBufferGetBytesPerRowOfPlane(frame, 0) : CVPixelBufferGetBytesPerRow(frame)
        let height = CVPixelBufferGetHeight(frame)
        let width = isPlanar ? CVPixelBufferGetWidth(frame) : CVPixelBufferGetWidth(frame) * 4
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        let columns = 48, rows = 160
        var result = [UInt8]()
        result.reserveCapacity(columns * rows)
        for row in 0..<rows {
            let line = bytes + (row * height / rows) * rowBytes
            for column in 0..<columns { result.append(line[column * width / columns] >> 3) }
        }
        return result
    }
}
