// SPDX-License-Identifier: AGPL-3.0-or-later
import Foundation
@main struct TunnelPolicyTests {
    static func main() throws {
        let saved: [String: Any] = ["client_prikey":"private", "deviceId":"d1", "controlUrl":"https://control.invalid", "auth_token":"device-token", "node_addr":"stale.invalid", "pq_private_seed":String(repeating:"cc", count:32)]
        let record = try TunnelPolicy.merge(saved, ["exitNode":false, "mtu":1420, "dns":["192.0.2.53"], "excludeRoutes":["192.168.1.0/24","2001:db8::/32"], "user_transport":"anytls"])
        let engine = try TunnelPolicy.engine(record)
        precondition(engine["private_key"] as? String == "private" && engine["use_exit"] as? String == "off")
        precondition(engine["bootstrap_timeout_secs"] as? Int == 25)
        precondition(engine["pq_private_seed"] as? String == String(repeating:"cc", count:32))
        precondition(engine["force_relay"] as? Bool == true && engine["relay_anytls"] as? Bool == true)
        precondition(engine["mtu"] as? Int == 1420 && engine["dns"] as? [String] == ["192.0.2.53"])
        let applied: [String:Any] = ["address_v4":"100.72.0.2", "address_v6":"fd00::2", "overlay_cidrs":["100.72.0.0/24", "fd00::/64", "0.0.0.0/0", "::/0"], "subnets":["10.0.0.0/8"], "selected_exit":String(repeating:"a", count:64), "dns":["192.0.2.54"], "mtu":1380]
        let split = try TunnelPolicy.plan(record, applied)
        precondition(!split.full && split.routes.allSatisfy { $0.length > 0 })
        precondition(split.routes.contains { $0.v6 && $0.length == 64 })
        precondition(split.excludes.contains { $0.v6 && $0.length == 32 })
        let fullRecord = try TunnelPolicy.merge(record, ["exitNode":true])
        let full = try TunnelPolicy.plan(fullRecord, applied)
        precondition(full.full && full.routes.count == 2 && full.routes.contains { $0.v6 && $0.length == 0 })
        precondition(full.excludes.allSatisfy { !$0.v6 })
        var noExit = applied; noExit.removeValue(forKey:"selected_exit")
        let unavailable = try TunnelPolicy.plan(fullRecord, noExit); precondition(!unavailable.full)
        for invalid in [["exitNode":"true"], ["mtu":true], ["dns":["host.invalid"]], ["excludeRoutes":["2001:db8::/129"]], ["user_transport":"unknown"]] as [[String:Any]] {
            do { _ = try TunnelPolicy.merge(saved, invalid); fatalError("accepted invalid settings") } catch {}
        }
        let v4 = Data([0x45, 0, 0, 20]); let v6 = Data([0x60, 0, 0, 0])
        let frame = PacketFraming.wrap(v4, family: 2, blockIPv6: true)!
        precondition(frame == Data([0, 0, 0, 2, 0x45, 0, 0, 20]))
        precondition(PacketFraming.unwrap(frame, blockIPv6: false)?.0 == v4)
        let ipv6Frame = PacketFraming.wrap(v6, family: 30, blockIPv6: false)!
        precondition(PacketFraming.unwrap(ipv6Frame, blockIPv6: false)?.0 == v6)
        precondition(PacketFraming.wrap(v6, family: 30, blockIPv6: true) == nil)
        precondition(PacketFraming.unwrap(ipv6Frame, blockIPv6: true) == nil)
        precondition(PacketFraming.unwrap(Data([0,0,0,2]), blockIPv6: false) == nil)
        precondition(PacketFraming.wrap(v6, family: 2, blockIPv6: false) == nil)
        var lifecycle = TunnelLifecycle(); let first = lifecycle.begin()
        precondition(!lifecycle.ready(first)); lifecycle.routesApplied(first); precondition(lifecycle.ready(first))
        _ = lifecycle.stop(); let second = lifecycle.begin(); lifecycle.routesApplied(first)
        precondition(!lifecycle.accepts(first) && !lifecycle.ready(second))
        lifecycle.routesApplied(second); precondition(lifecycle.ready(second)); _ = lifecycle.stop(); precondition(!lifecycle.accepts(second))

        var statsStore = TunnelStatsStore()
        precondition(statsStore.encodedResponse() == nil)
        statsStore.begin(1)
        statsStore.setOverlay("100.72.16.5", generation: 1)
        let stats1 = #"{"peers":[{"name":"office-mac","pubkey":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","endpoint":"203.0.113.10:51820","transport":"udp-direct","lastHandshakeMs":1700000123000,"rxBytes":1024,"txBytes":2048,"rttMs":7}]}"#
        precondition(!statsStore.update(json: stats1, generation: 0))
        precondition(statsStore.update(json: stats1, generation: 1))
        let decoded1 = TunnelStats.decodeAppResponse(statsStore.encodedResponse()!)!
        precondition(decoded1.overlayV4 == "100.72.16.5" && decoded1.peers.count == 1)
        precondition(decoded1.peers[0]["name"] as? String == "office-mac")
        precondition(decoded1.peers[0]["rxBytes"] as? Int64 == 1024)
        precondition(decoded1.peers[0]["txBytes"] as? Int64 == 2048)
        precondition(decoded1.peers[0]["rttMs"] as? Int == 7)

        let stats2 = #"{"forceRelay":true,"relayConnected":false,"peers":[{"name":"office-mac","pubkey":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","endpoint":"203.0.113.10:51820","transport":"udp-direct","lastHandshakeMs":1700000126000,"rxBytes":4096,"txBytes":8192,"rttMs":5}]}"#
        precondition(statsStore.update(json: stats2, generation: 1))
        let decoded2 = TunnelStats.decodeAppResponse(statsStore.encodedResponse()!)!
        precondition(decoded2.forceRelay && !decoded2.relayConnected)
        precondition((decoded2.peers[0]["rxBytes"] as? Int64 ?? 0) > (decoded1.peers[0]["rxBytes"] as? Int64 ?? 0))
        precondition((decoded2.peers[0]["txBytes"] as? Int64 ?? 0) > (decoded1.peers[0]["txBytes"] as? Int64 ?? 0))

        // New generation rejects stale generation stats and clears previous peers.
        statsStore.begin(2)
        precondition(!statsStore.update(json: stats2, generation: 1))
        precondition(TunnelStats.decodeAppResponse(statsStore.encodedResponse()!)!.peers.isEmpty)
        statsStore.clear()
        precondition(statsStore.encodedResponse() == nil)
        // Gate 1 (BUG-IOS-01): real Darwin AF_UNIX SOCK_DGRAM buffer tuning + 65535B high-MTU atomic frame.
        var pair: [Int32] = [-1, -1]
        precondition(socketpair(AF_UNIX, SOCK_DGRAM, 0, &pair) == 0)
        defer { Darwin.close(pair[0]); Darwin.close(pair[1]) }
        PacketSocketTuning.configureBuffers(pair[0])
        PacketSocketTuning.configureBuffers(pair[1])
        precondition(PacketSocketTuning.socketBufferSize(pair[0], option: SO_SNDBUF) >= 131_072)
        precondition(PacketSocketTuning.socketBufferSize(pair[1], option: SO_RCVBUF) >= 524_288)
        var maxV4 = Data(repeating: 0x42, count: 65535)
        maxV4[0] = 0x45
        let maxFrame = PacketFraming.wrap(maxV4, family: UInt32(AF_INET), blockIPv6: false)!
        precondition(maxFrame.count == 65539)
        let sentMax = maxFrame.withUnsafeBytes { Darwin.send(pair[0], $0.baseAddress, $0.count, 0) }
        precondition(sentMax == maxFrame.count)
        var recvMax = [UInt8](repeating: 0, count: 65539)
        let gotMax = Darwin.recv(pair[1], &recvMax, recvMax.count, 0)
        precondition(gotMax == maxFrame.count)
        precondition(PacketFraming.unwrap(Data(recvMax.prefix(gotMax)), blockIPv6: false)?.0 == maxV4)

        // Gate 4 (BUG-IOS-04): bootstrap retry diagnostics propagate and clear across generations.
        var diagStore = TunnelStatsStore()
        diagStore.begin(10)
        let retryJson = #"{"peers":[],"bootstrapStatus":"retrying","retryAttempt":2,"lastControlError":"Control server unreachable (attempt 2): connection timed out"}"#
        precondition(diagStore.update(json: retryJson, generation: 10))
        let diagDecoded = TunnelStats.decodeAppResponse(diagStore.encodedResponse()!)!
        precondition(diagDecoded.bootstrapStatus == "retrying" && diagDecoded.retryAttempt == 2)
        precondition(diagDecoded.lastControlError == "Control server unreachable (attempt 2): connection timed out")
        diagStore.begin(11)
        let clearedDecoded = TunnelStats.decodeAppResponse(diagStore.encodedResponse()!)!
        precondition(clearedDecoded.lastControlError == nil && clearedDecoded.retryAttempt == 0)

        // Gate 4b (BUG-IOS-04b): App Group TunnelDiagnosticsStore persists bootstrap & terminal failures,
        // unwraps JSON engine errors, redacts secrets, expires stale records, and clears cleanly.
        let diagSuite = "fluxpeer-diag-test-\(UUID().uuidString)"
        guard let diagDefaults = UserDefaults(suiteName: diagSuite) else { fatalError("diag suite unavailable") }
        defer { diagDefaults.removePersistentDomain(forName: diagSuite) }
        let appDiag = TunnelDiagnosticsStore(defaults: diagDefaults)
        let unwrapped = TunnelDiagnosticsStore.extractEngineError(#"{"error":"Control server unreachable (attempt 3): POST https://u:pw@ctl.example Bearer tok123 auth_token=sec999 key=\#(String(repeating: "ab", count: 32))"}"#)
        precondition(unwrapped.contains("Control server unreachable (attempt 3)"))
        precondition(!unwrapped.contains("pw") && !unwrapped.contains("tok123") && !unwrapped.contains("sec999") && !unwrapped.contains("abababab"))
        appDiag.recordBootstrap(error: "Control server unreachable (attempt 2): timed out", attempt: 2, nowMs: 1_000_000)
        let bootRead = appDiag.readBootstrap(maxAgeMs: 60_000, nowMs: 1_010_000)
        precondition(bootRead?.attempt == 2 && bootRead?.error.contains("attempt 2") == true)
        precondition(appDiag.readBootstrap(maxAgeMs: 60_000, nowMs: 1_200_000) == nil) // expired negative control
        appDiag.recordFailure(message: unwrapped, nowMs: 2_000_000)
        precondition(appDiag.readFailure(maxAgeMs: 300_000, nowMs: 2_050_000)?.contains("Control server unreachable") == true)
        precondition(appDiag.readFailure(maxAgeMs: 300_000, nowMs: 2_500_000) == nil) // expired negative control

        // Gate 4b disconnect resolver positive & negative controls:
        // 1) Unexpected disconnect with persisted failure -> state=error without redundant OS query.
        let rFailure = appDiag.resolveDisconnected(wasUserStopped: false, hadActiveAttempt: true, nowMs: 2_050_000)
        precondition(rFailure.state == "error" && (rFailure.lastControlError?.contains("Control server unreachable") == true) && !rFailure.shouldQuerySystemError)
        // 2) Negative control: user-initiated stop clears persisted failure and MUST NOT surface error or query OS.
        let rUserStop = appDiag.resolveDisconnected(wasUserStopped: true, hadActiveAttempt: true, nowMs: 2_050_000)
        precondition(rUserStop.state == "disconnected" && rUserStop.lastControlError == nil && !rUserStop.shouldQuerySystemError)
        precondition(appDiag.readFailure(nowMs: 2_050_000) == nil && appDiag.readBootstrap(nowMs: 2_050_000) == nil)
        // 3) OS 25s start timeout killed extension before fail() ran, leaving only bootstrap retry error -> state=error.
        appDiag.recordBootstrap(error: "Control server unreachable after 25s", attempt: 4, nowMs: 3_000_000)
        let rTimeoutKill = appDiag.resolveDisconnected(wasUserStopped: false, hadActiveAttempt: true, nowMs: 3_010_000)
        precondition(rTimeoutKill.state == "error" && rTimeoutKill.lastControlError == "Control server unreachable after 25s" && !rTimeoutKill.shouldQuerySystemError)
        // 4) Negative control: cold launch (hadActiveAttempt=false) MUST clear stale App Group failure/bootstrap
        //    and MUST NOT surface a stale error banner or query stale OS disconnect error.
        appDiag.recordFailure(message: "Stale error from previous app session", nowMs: 3_005_000)
        appDiag.recordBootstrap(error: "Stale bootstrap from previous session", attempt: 3, nowMs: 3_005_000)
        let rColdLaunch = appDiag.resolveDisconnected(wasUserStopped: false, hadActiveAttempt: false, nowMs: 3_010_000)
        precondition(rColdLaunch.state == "disconnected" && rColdLaunch.lastControlError == nil && !rColdLaunch.shouldQuerySystemError)
        precondition(appDiag.readFailure(nowMs: 3_010_000) == nil && appDiag.readBootstrap(nowMs: 3_010_000) == nil)
        // 5) Unexpected disconnect after active attempt with empty App Group falls back to iOS fetchLastDisconnectError.
        let rFallback = appDiag.resolveDisconnected(wasUserStopped: false, hadActiveAttempt: true, nowMs: 3_010_000)
        precondition(rFallback.state == "disconnected" && rFallback.lastControlError == nil && rFallback.shouldQuerySystemError)

        print("TunnelPolicyTests: settings, families, socket buffers, 65535B atomic frame, generation lifecycle, live stats and bootstrap diagnostics passed")
    }
}
