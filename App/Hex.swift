import Foundation
import Darwin

/// Use Hex's documented owner-only endpoint. No external URL, redirects or transcript data.
final class HexProbe: @unchecked Sendable {
    private struct Endpoint: Decodable {
        let port: UInt16
        let token: String
        let pid: Int32
    }
    private struct Reply: Decodable {
        struct Capture: Decodable { let state: String }
        let version: Int
        let status: String
        let pid: Int32?
        let capture: Capture?
    }
    private let transport = DispatchQueue(label: "wtf.zayd.offcomms.hex", qos: .userInitiated)
    // Owned exclusively by transport. Never retain a capture result here.
    private var cached: (stamp: stat, endpoint: Endpoint)?
    private let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/hex/local-api.json")
    private var version = 6
    private var inFlight = false
    private var lastPoll = -Double.infinity
    private(set) var lastSuccess = -Double.infinity
    private var lastState = "unknown"
    private var pid: pid_t = 0
    private var generation = 0
    private let queue: DispatchQueue

    init(queue: DispatchQueue) { self.queue = queue }
    func read(now: Double, process: pid_t?) -> String? {
        if (process ?? 0) != pid {
            pid = process ?? 0
            generation += 1
            lastState = "unknown"
            lastSuccess = -Double.infinity
            inFlight = false
            lastPoll = -Double.infinity
        }
        guard pid != 0 else { return nil }
        if !inFlight && now - lastPoll >= 0.039 {
            lastPoll = now
            poll(generation)
        }
        return now - lastSuccess < 0.090 ? lastState : "unknown"
    }
    private func discover() -> Endpoint? {
        var info = stat()
        guard lstat(file.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_uid == getuid(), info.st_mode & 0o077 == 0, info.st_size <= 8192 else { return nil }
        if let cached, cached.stamp.st_ino == info.st_ino, cached.stamp.st_size == info.st_size,
           cached.stamp.st_mtimespec.tv_sec == info.st_mtimespec.tv_sec,
           cached.stamp.st_mtimespec.tv_nsec == info.st_mtimespec.tv_nsec { return cached.endpoint }
        guard let data = try? Data(contentsOf: file),
              let endpoint = try? JSONDecoder().decode(Endpoint.self, from:data) else { return nil }
        cached = (info, endpoint)
        return endpoint
    }
    private func status(pid: pid_t, version: Int) -> Reply? {
        guard let endpoint = discover(), endpoint.pid == pid else { return nil }
        var body = Data(count:16384)
        let count = body.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
            Array(endpoint.token.utf8).withUnsafeBufferPointer { token in
                offcomms_status(endpoint.port, UInt32(version), token.baseAddress, token.count,
                                out.bindMemory(to:UInt8.self).baseAddress, out.count)
            }
        }
        guard count > 0 else { cached = nil; return nil }
        body.count = count
        return try? JSONDecoder().decode(Reply.self, from:body)
    }
    private func poll(_ ticket: Int) {
        inFlight = true
        let sentAt = lastPoll
        transport.async { [weak self, pid, version] in
            guard let self else { return }
            let reply = self.status(pid:pid,version:version)
            self.queue.async { [weak self] in
                guard let self, self.generation == ticket else { return }
                self.inFlight = false
                guard let reply else { self.lastState = "unknown"; return }
                if reply.version != self.version && (1...100).contains(reply.version) {
                    self.version = reply.version
                }
                guard reply.status == "status", reply.pid == self.pid, let capture = reply.capture else {
                    self.lastState = "unknown"
                    return
                }
                self.lastSuccess = sentAt
                self.lastState = capture.state
            }
        }
    }
}
