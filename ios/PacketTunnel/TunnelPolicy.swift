// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
import Darwin

struct TunnelOptions: Decodable {
    var exitNode: Bool?; var use_exit: String?; var dns: [String]?
    var mtu: Int?; var mtuExplicit: Bool?; var excludeRoutes: [String]?; var user_transport: String?
}
struct TunnelPrefix: Equatable {
    let address: String; let length: Int; let v6: Bool
    init(_ raw: String) throws {
        let parts = raw.split(separator: "/", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let first = parts.first else { throw TunnelPolicy.error("Invalid prefix") }
        address = String(first); v6 = address.contains(":")
        var bytes = [UInt8](repeating: 0, count: 16)
        guard inet_pton(v6 ? AF_INET6 : AF_INET, address, &bytes) == 1 else { throw TunnelPolicy.error("Expected IP literal") }
        let maximum = v6 ? 128 : 32
        if parts.count == 2 {
            guard let value = Int(parts[1]), (0...maximum).contains(value) else { throw TunnelPolicy.error("Invalid prefix length") }
            length = value
        } else { length = maximum }
    }
    var mask: String {
        let bits: UInt32 = length == 0 ? 0 : UInt32.max << (32 - min(length, 32))
        return "\((bits >> 24) & 255).\((bits >> 16) & 255).\((bits >> 8) & 255).\(bits & 255)"
    }
}
struct TunnelPlan {
    let v4: String; let v6: String?; let routes: [TunnelPrefix]; let excludes: [TunnelPrefix]
    let dns: [String]; let mtu: Int; let full: Bool
}
enum TunnelPolicy {
    static func error(_ message: String) -> NSError { NSError(domain: "fluxpeer.tunnel", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    static func options(_ record: [String: Any]) throws -> TunnelOptions {
        try JSONDecoder().decode(TunnelOptions.self, from: JSONSerialization.data(withJSONObject: record))
    }
    static func merge(_ saved: [String: Any], _ current: [String: Any]) throws -> [String: Any] {
        var record = saved
        for key in ["use_exit", "exitNode", "dns", "mtu", "mtuExplicit", "excludeRoutes", "user_transport"] {
            if let value = current[key] { record[key] = value }
        }
        if current["exitNode"] != nil && current["use_exit"] == nil { record.removeValue(forKey: "use_exit") }
        _ = try engine(record)
        return record
    }
    static func engine(_ record: [String: Any]) throws -> [String: Any] {
        let options = try options(record)
        var result: [String: Any] = ["listen_port": 0, "tun_name": "fp0", "prefix_len": 32, "exit_veto": true, "bootstrap_timeout_secs": 25]
        for (old, new) in [("client_prikey", "private_key"), ("deviceId", "device_id"), ("controlUrl", "control_server"), ("auth_token", "auth_token")] {
            guard let value = record[old] as? String, !value.isEmpty else { throw error("Missing \(old); rejoin required") }
            result[new] = value
        }
        let mode = options.user_transport.flatMap { $0.isEmpty ? nil : $0 } ?? "auto"
        guard ["auto", "anytls", "tcp-bond"].contains(mode) else { throw error("Unsupported transport") }
        let exit = options.use_exit ?? (options.exitNode == true ? "auto" : "off")
        guard ["off", "auto"].contains(exit) || (exit.count == 64 && exit.allSatisfy { $0.isHexDigit }) else { throw error("Invalid use_exit") }
        result["use_exit"] = exit
        result["force_relay"] = mode != "auto"; result["relay_anytls"] = mode == "anytls"; result["relay_bond"] = mode == "tcp-bond"
        if let mtu = options.mtu, options.mtuExplicit ?? (mtu != 1380) {
            guard (1280...65535).contains(mtu) else { throw error("Invalid MTU") }; result["mtu"] = mtu
        }
        for dns in options.dns ?? [] { _ = try literal(dns) }
        for prefix in options.excludeRoutes ?? [] { _ = try TunnelPrefix(prefix) }
        if let pqSeed = record["pq_private_seed"] as? String, !pqSeed.isEmpty {
            result["pq_private_seed"] = pqSeed
        }
        result["dns"] = options.dns ?? []; result["exclude_routes"] = options.excludeRoutes ?? []
        return result
    }
    static func literal(_ raw: String) throws -> TunnelPrefix {
        guard !raw.contains("/") else { throw error("Expected address without prefix") }
        return try TunnelPrefix(raw)
    }
    static func plan(_ record: [String: Any], _ applied: [String: Any]) throws -> TunnelPlan {
        let options = try options(record); let engine = try engine(record)
        guard let address = applied["address_v4"] as? String, !(try literal(address)).v6 else { throw error("Missing IPv4 overlay address") }
        let selected = applied["selected_exit"] as? String
        let full = engine["use_exit"] as? String != "off" && selected?.isEmpty == false
        let prefixes = (applied["overlay_cidrs"] as? [String] ?? []) + (applied["subnets"] as? [String] ?? [])
        var routes = try prefixes.map(TunnelPrefix.init).filter { $0.length > 0 }
        if full { routes = try [TunnelPrefix("0.0.0.0/0"), TunnelPrefix("::/0")] }
        var v6 = applied["address_v6"] as? String
        if v6 == "" { v6 = nil }
        if let address = v6, !(try literal(address)).v6 { throw error("Invalid IPv6 overlay address") }
        // A local placeholder lets NE capture and discard IPv6 when the control
        // assigns only IPv4. It is never used as a server or carrier endpoint.
        if v6 == nil && routes.contains(where: { $0.v6 }) { v6 = "fd00::1" }
        let excludes = try (options.excludeRoutes ?? []).map(TunnelPrefix.init).filter { !full || !$0.v6 }
        let dns = options.dns.flatMap { $0.isEmpty ? nil : $0 } ?? (applied["dns"] as? [String] ?? [])
        for address in dns { _ = try literal(address) }
        let mtu = engine["mtu"] as? Int ?? applied["mtu"] as? Int ?? 1380
        guard (1280...65535).contains(mtu) else { throw error("Invalid applied MTU") }
        return TunnelPlan(v4: address, v6: v6, routes: routes, excludes: excludes, dns: dns, mtu: mtu, full: full)
    }
}

/// The iOS TUN codec carries a four-byte, network-order address family.
enum PacketFraming {
    static func wrap(_ packet: Data, family: UInt32, blockIPv6: Bool) -> Data? {
        guard let first = packet.first, packet.count <= 65535,
              (first >> 4 == 4 && family == AF_INET) || (first >> 4 == 6 && family == AF_INET6),
              !(blockIPv6 && first >> 4 == 6) else { return nil }
        var header = family.bigEndian
        var frame = withUnsafeBytes(of: &header) { Data($0) }; frame.append(packet); return frame
    }
    static func unwrap(_ frame: Data, blockIPv6: Bool) -> (Data, NSNumber)? {
        guard frame.count > 4 else { return nil }
        let packet = Data(frame.dropFirst(4)); guard let first = packet.first else { return nil }
        let family = first >> 4 == 4 ? AF_INET : AF_INET6
        guard let expected = wrap(packet, family: UInt32(family), blockIPv6: blockIPv6), expected == frame else { return nil }
        return (packet, NSNumber(value: family))
    }
}

/// Enlarge Darwin `AF_UNIX` `SOCK_DGRAM` buffers (`SO_SNDBUF`/`SO_RCVBUF`) beyond
/// the 2 KiB / 4 KiB kernel defaults so high-MTU packets and multi-MiB bursts never
/// trip `EMSGSIZE` or `ENOBUFS`.
enum PacketSocketTuning {
    static func configureBuffers(_ fd: Int32) {
        for var size: Int32 in [1_048_576, 524_288, 262_144, 131_072] {
            if setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &size, socklen_t(MemoryLayout<Int32>.size)) == 0 {
                break
            }
        }
        for var size: Int32 in [4_194_304, 2_097_152, 1_048_576, 524_288] {
            if setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &size, socklen_t(MemoryLayout<Int32>.size)) == 0 {
                break
            }
        }
    }

    static func socketBufferSize(_ fd: Int32, option: Int32) -> Int32 {
        var value: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        guard getsockopt(fd, SOL_SOCKET, option, &value, &len) == 0 else { return -1 }
        return value
    }
}

/// Generation-fenced live peer list and traffic counters shared between the
/// PacketTunnel extension (producer) and Runner plugin (IPC consumer).
struct TunnelStatsStore {
    private(set) var generation: UInt64 = 0
    private(set) var active = false
    private(set) var overlayV4: String?
    private(set) var peers: [[String: Any]] = []
    private(set) var forceRelay = false
    private(set) var relayConnected = true
    private(set) var bootstrapStatus: String?
    private(set) var retryAttempt = 0
    private(set) var lastControlError: String?

    mutating func begin(_ generation: UInt64) {
        self.generation = generation
        self.active = true
        self.overlayV4 = nil
        self.peers = []
        self.forceRelay = false
        self.relayConnected = true
        self.bootstrapStatus = nil
        self.retryAttempt = 0
        self.lastControlError = nil
    }

    mutating func setOverlay(_ overlayV4: String?, generation: UInt64) {
        guard active && self.generation == generation else { return }
        self.overlayV4 = overlayV4
    }

    @discardableResult
    mutating func update(json: String, generation: UInt64) -> Bool {
        guard active && self.generation == generation,
              let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawPeers = object["peers"] as? [[String: Any]]
        else { return false }
        self.peers = TunnelStats.normalizePeers(rawPeers)
        self.forceRelay = (object["forceRelay"] as? Bool) ?? false
        self.relayConnected = (object["relayConnected"] as? Bool) ?? true
        self.bootstrapStatus = (object["bootstrapStatus"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        self.retryAttempt = (object["retryAttempt"] as? NSNumber)?.intValue ?? 0
        self.lastControlError = (object["lastControlError"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return true
    }

    func encodedResponse() -> Data? {
        guard active else { return nil }
        var payload: [String: Any] = [
            "generation": generation,
            "peers": peers,
            "forceRelay": forceRelay,
            "relayConnected": relayConnected,
            "retryAttempt": retryAttempt,
        ]
        if let overlayV4, !overlayV4.isEmpty { payload["overlayV4"] = overlayV4 }
        if let bootstrapStatus, !bootstrapStatus.isEmpty { payload["bootstrapStatus"] = bootstrapStatus }
        if let lastControlError, !lastControlError.isEmpty { payload["lastControlError"] = lastControlError }
        return try? JSONSerialization.data(withJSONObject: payload)
    }

    mutating func clear() {
        active = false
        overlayV4 = nil
        peers = []
        forceRelay = false
        relayConnected = true
        bootstrapStatus = nil
        retryAttempt = 0
        lastControlError = nil
    }
}

enum TunnelStats {
    static func normalizePeers(_ raw: [[String: Any]]) -> [[String: Any]] {
        raw.compactMap { item in
            let pubkey = (item["pubkey"] as? String) ?? (item["public_key"] as? String) ?? ""
            let rawName = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let name = rawName.isEmpty ? (pubkey.isEmpty ? "peer" : String(pubkey.prefix(8))) : rawName
            let endpoint = (item["endpoint"] as? String).flatMap { !$0.isEmpty && $0 != "null" ? $0 : nil }
            let rawTransport = (item["transport"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let transport = rawTransport.isEmpty ? (endpoint != nil ? "udp-direct" : "relay") : rawTransport
            var peer: [String: Any] = [
                "name": name,
                "pubkey": pubkey,
                "transport": transport,
                "rxBytes": (item["rxBytes"] as? NSNumber)?.int64Value ?? 0,
                "txBytes": (item["txBytes"] as? NSNumber)?.int64Value ?? 0,
            ]
            if let endpoint { peer["endpoint"] = endpoint }
            if let hs = (item["lastHandshakeMs"] as? NSNumber)?.int64Value { peer["lastHandshakeMs"] = hs }
            if let rtt = (item["rttMs"] as? NSNumber)?.intValue { peer["rttMs"] = rtt }
            if let sec = item["security"] as? [String: Any] { peer["security"] = sec }
            return peer
        }
    }

    static func decodeAppResponse(_ data: Data) -> (
        overlayV4: String?,
        peers: [[String: Any]],
        forceRelay: Bool,
        relayConnected: Bool,
        bootstrapStatus: String?,
        retryAttempt: Int,
        lastControlError: String?
    )? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawPeers = obj["peers"] as? [[String: Any]]
        else { return nil }
        let overlayV4 = (obj["overlayV4"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let forceRelay = (obj["forceRelay"] as? Bool) ?? false
        let relayConnected = (obj["relayConnected"] as? Bool) ?? true
        let bootstrapStatus = (obj["bootstrapStatus"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let retryAttempt = (obj["retryAttempt"] as? NSNumber)?.intValue ?? 0
        let lastControlError = (obj["lastControlError"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return (overlayV4, normalizePeers(rawPeers), forceRelay, relayConnected, bootstrapStatus, retryAttempt, lastControlError)
    }
}

/// Shared App Group diagnostic channel between PacketTunnel (extension process)
/// and Runner (app process). Needed because iOS queues/drops `handleAppMessage`
/// while `startTunnel` is still in flight and tears down the extension process
/// immediately on `cancelTunnelWithError`, leaving `NEVPNStatus.disconnected`
/// with no error detail unless persisted across processes.
struct TunnelDiagnosticsStore {
    static let appGroup = "group.org.fluxpeer.ios"
    private static let failureKey = "__last_tunnel_failure"
    private static let bootstrapKey = "__last_tunnel_bootstrap"

    let defaults: UserDefaults

    init(defaults: UserDefaults = UserDefaults(suiteName: TunnelDiagnosticsStore.appGroup) ?? .standard) {
        self.defaults = defaults
    }

    static func extractEngineError(_ raw: String) -> String {
        if let data = raw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let msg = obj["error"] as? String,
           !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return sanitize(msg)
        }
        return sanitize(raw)
    }

    static func sanitize(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Redact embedded URL credentials (`https://user:pass@host` -> `https://[redacted]@host`).
        if let regex = try? NSRegularExpression(pattern: "(https?://)[^/\\s@]+@", options: [.caseInsensitive]) {
            text = regex.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: "$1[redacted]@"
            )
        }
        if let regex = try? NSRegularExpression(pattern: "Bearer\\s+[A-Za-z0-9._~+/=-]+", options: [.caseInsensitive]) {
            text = regex.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: "Bearer [redacted]"
            )
        }
        if let regex = try? NSRegularExpression(pattern: "(auth[_-]?token|private[_-]?key|client_prikey|password|secret)[\"']?\\s*[:=]\\s*[\"']?[^\\s,}\\]]+", options: [.caseInsensitive]) {
            text = regex.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: "$1=[redacted]"
            )
        }
        if let regex = try? NSRegularExpression(pattern: "\\b[0-9a-fA-F]{32,}\\b", options: []) {
            text = regex.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: "[redacted-key]"
            )
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "Connection failed" }
        if text.count > 180 { return String(text.prefix(179)) + "…" }
        return text
    }

    func recordBootstrap(error: String, attempt: Int, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        let payload: [String: Any] = [
            "error": Self.sanitize(error),
            "attempt": max(1, attempt),
            "ts": nowMs,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let raw = String(data: data, encoding: .utf8) {
            defaults.set(raw, forKey: Self.bootstrapKey)
        }
    }

    func clearBootstrap() {
        defaults.removeObject(forKey: Self.bootstrapKey)
    }

    func readBootstrap(maxAgeMs: Int64 = 120_000, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> (error: String, attempt: Int)? {
        guard let raw = defaults.string(forKey: Self.bootstrapKey),
              let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let err = obj["error"] as? String, !err.isEmpty,
              let ts = (obj["ts"] as? NSNumber)?.int64Value,
              nowMs - ts <= maxAgeMs
        else { return nil }
        let attempt = (obj["attempt"] as? NSNumber)?.intValue ?? 1
        return (err, max(1, attempt))
    }

    func recordFailure(message: String, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        let payload: [String: Any] = [
            "error": Self.sanitize(message),
            "ts": nowMs,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let raw = String(data: data, encoding: .utf8) {
            defaults.set(raw, forKey: Self.failureKey)
        }
    }

    func readFailure(maxAgeMs: Int64 = 300_000, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> String? {
        guard let raw = defaults.string(forKey: Self.failureKey),
              let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let err = obj["error"] as? String, !err.isEmpty,
              let ts = (obj["ts"] as? NSNumber)?.int64Value,
              nowMs - ts <= maxAgeMs
        else { return nil }
        return err
    }

    func clearAll() {
        defaults.removeObject(forKey: Self.failureKey)
        defaults.removeObject(forKey: Self.bootstrapKey)
    }

    struct DisconnectResolution: Equatable {
        let state: String
        let lastControlError: String?
        let shouldQuerySystemError: Bool
    }

    /// Resolves a `.disconnected` transition deterministically so user-initiated
    /// stops and cold-start idle states never surface stale errors, while unexpected
    /// start/runtime failures (including OS start timeouts that kill the extension
    /// before `fail()` finishes) always surface a sanitized error state.
    func resolveDisconnected(
        wasUserStopped: Bool,
        hadActiveAttempt: Bool,
        nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) -> DisconnectResolution {
        if wasUserStopped || !hadActiveAttempt {
            clearAll()
            return DisconnectResolution(state: "disconnected", lastControlError: nil, shouldQuerySystemError: false)
        }
        if let failure = readFailure(nowMs: nowMs) {
            return DisconnectResolution(state: "error", lastControlError: failure, shouldQuerySystemError: false)
        }
        if let boot = readBootstrap(nowMs: nowMs) {
            return DisconnectResolution(state: "error", lastControlError: boot.error, shouldQuerySystemError: false)
        }
        return DisconnectResolution(
            state: "disconnected",
            lastControlError: nil,
            shouldQuerySystemError: true
        )
    }
}
