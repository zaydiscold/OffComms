import Foundation

/// Time is monotonic. Only an explicit all-clear can let the call hear speech.
struct Decision {
    private var previousFn = false
    private var resumeAt = -Double.infinity

    mutating func update(now: Double, hex: String?, fn: Bool, active: Set<String>, uncertain: Bool) -> Bool {
        if hex != nil && fn && !previousFn {
            resumeAt = max(resumeAt, now + 0.50)
        }
        previousFn = fn
        let unsafeHex = hex.map { $0 != "idle" && $0 != "transcribing" } ?? false
        if uncertain || unsafeHex || !active.isEmpty {
            resumeAt = max(resumeAt, now + 0.20)
            return true
        }
        return now < resumeAt
    }
}
