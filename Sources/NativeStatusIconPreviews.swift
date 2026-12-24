import AppKit
import Combine

/// Main-thread state for the thumbnails displayed in the overflow panel.
@MainActor
final class NativeStatusIconPreviews: ObservableObject {
    @Published private(set) var images: [StatusIconWindow: NativeStatusIcon] = [:]

    private struct Entry {
        var refresh = IconRefreshInterval()
        var due: ContinuousClock.Instant
    }

    private let clock = ContinuousClock()
    private let hasAccess: () -> Bool
    private let capture: ([StatusIconWindow]) async -> [StatusIconWindow: NativeStatusIcon]
    private var isVisible = false
    private var targets: Set<StatusIconWindow> = []
    private var entries: [StatusIconWindow: Entry] = [:]
    private var worker: Task<Void, Never>?

    init(hasAccess: @escaping () -> Bool = CGPreflightScreenCaptureAccess,
         capture: @escaping ([StatusIconWindow]) async -> [StatusIconWindow: NativeStatusIcon] = NativeStatusIconCapture.capture) {
        self.hasAccess = hasAccess
        self.capture = capture
    }

    func setVisible(_ visible: Bool) {
        guard visible != isVisible else { return }
        isVisible = visible
        _ = checkAccess()
        if visible {
            startIfNeeded()
        } else {
            worker?.cancel()
            entries.removeAll()
        }
    }

    func setTargets(_ windows: [StatusIconWindow]) {
        let next = Set(windows)
        guard next != targets else { return }
        targets = next
        worker?.cancel()
        entries = entries.filter { next.contains($0.key) }
        if images.keys.contains(where: { !next.contains($0) }) {
            images = images.filter { next.contains($0.key) }
        }
        startIfNeeded()
    }

    private func startIfNeeded() {
        guard isVisible, !targets.isEmpty, worker == nil else { return }
        guard checkAccess() else { return }
        // Wait for an in-flight system request to return before starting another worker.
        worker = Task {
            await refreshWhileVisible()
            worker = nil
            if Task.isCancelled { startIfNeeded() }
        }
    }

    private func checkAccess() -> Bool {
        guard hasAccess() else {
            if !images.isEmpty { images = [:] }
            entries.removeAll()
            return false
        }
        return true
    }

    private func refreshWhileVisible() async {
        while isVisible && !Task.isCancelled {
            guard checkAccess() else { return }
            let now = clock.now
            let due = targets.filter { (entries[$0]?.due ?? now) <= now }
            if due.isEmpty {
                guard let next = entries.values.map(\.due).min() else { return }
                try? await Task.sleep(until: next, tolerance: .milliseconds(200), clock: clock)
                continue
            }

            let frames = await capture(due.sorted { $0.id < $1.id })
            guard isVisible, !Task.isCancelled else { return }
            guard checkAccess() else { return }
            let finishedAt = clock.now
            var updated = images
            var changed = false
            for target in due {
                var entry = entries[target] ?? Entry(due: now)
                let frame = frames[target]
                let interval = entry.refresh.nextDelay(fingerprint: frame?.fingerprint)
                entry.due = finishedAt.advanced(by: .seconds(interval))
                entries[target] = entry
                if let frame, updated[target]?.fingerprint != frame.fingerprint {
                    updated[target] = frame
                    changed = true
                }
            }
            if changed { images = updated }
        }
    }
}

struct IconRefreshInterval {
    private var lastFingerprint: Int?
    private var unchanged = 0
    private var failures = 0

    mutating func nextDelay(fingerprint: Int?) -> Int {
        guard let fingerprint else {
            unchanged = 0
            failures = min(failures + 1, 3)
            switch failures {
            case 1: return 6
            case 2: return 15
            default: return 30
            }
        }
        if failures == 0 && lastFingerprint == fingerprint {
            unchanged = min(unchanged + 1, 3)
        } else {
            unchanged = 0
        }
        failures = 0
        lastFingerprint = fingerprint
        switch unchanged {
        case 0, 1: return 3
        case 2: return 6
        default: return 12
        }
    }
}
