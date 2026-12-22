// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxpeer/join/join_page.dart';
import 'package:fluxpeer/models/models.dart';

void main() {
  group('Live peer stats snapshot parsing', () {
    test('parses live peer list and monotonic traffic increments', () {
      final first = FxStateSnapshot.fromJson({
        'state': 'connected',
        'networkId': 'v2.net',
        'overlayV4': '100.72.16.1',
        'connectedAtMs': 1700000100000,
        'generation': 3,
        'peers': [
          {
            'name': 'office-mac',
            'pubkey': 'a' * 64,
            'endpoint': '203.0.113.10:51820',
            'transport': 'udp-direct',
            'lastHandshakeMs': 1700000123000,
            'rxBytes': 2048,
            'txBytes': 4096,
            'rttMs': 6,
          },
          {
            'name': 'home-nas',
            'pubkey': 'b' * 64,
            'endpoint': null,
            'transport': 'relay',
            'lastHandshakeMs': null,
            'rxBytes': 0,
            'txBytes': 512,
            'rttMs': null,
          },
        ],
      });

      expect(first.state, FxConnState.connected);
      expect(first.connectedAtMs, 1700000100000);
      expect(first.peers, hasLength(2));
      expect(first.peers[0].name, 'office-mac');
      expect(first.peers[0].endpoint, '203.0.113.10:51820');
      expect(first.peers[0].transport, FxTransport.udpDirect);
      expect(first.peers[0].lastHandshakeMs, 1700000123000);
      expect(first.peers[0].rxBytes, 2048);
      expect(first.peers[0].txBytes, 4096);
      expect(first.peers[0].rttMs, 6);

      expect(first.peers[1].name, 'home-nas');
      expect(first.peers[1].endpoint, isNull);
      expect(first.peers[1].transport, FxTransport.relay);
      expect(first.peers[1].lastHandshakeMs, isNull);
      expect(first.peers[1].rttMs, isNull);

      final second = FxStateSnapshot.fromJson({
        'state': 'connected',
        'networkId': 'v2.net',
        'overlayV4': '100.72.16.1',
        'connectedAtMs': 1700000100000,
        'generation': 3,
        'peers': [
          {
            'name': 'office-mac',
            'pubkey': 'a' * 64,
            'endpoint': '203.0.113.10:51820',
            'transport': 'udp-direct',
            'lastHandshakeMs': 1700000126000,
            'rxBytes': 16384,
            'txBytes': 32768,
            'rttMs': 4,
          },
        ],
      });

      expect(second.peers[0].rxBytes, greaterThan(first.peers[0].rxBytes));
      expect(second.peers[0].txBytes, greaterThan(first.peers[0].txBytes));
      expect(second.connectedAtMs, equals(first.connectedAtMs));
    });

    test('parses bootstrap control retry diagnostics while connecting', () {
      final snap = FxStateSnapshot.fromJson({
        'state': 'connecting',
        'networkId': 'v2.net',
        'retryAttempt': 2,
        'lastControlError': 'Control server unreachable (attempt 2): timed out',
        'peers': [],
      });
      expect(snap.state, FxConnState.connecting);
      expect(snap.retryAttempt, 2);
      expect(snap.lastControlError, 'Control server unreachable (attempt 2): timed out');
    });
  });

  group('sanitizeJoinError', () {
    test('surfaces concise platform error messages', () {
      final msg = sanitizeJoinError(
        PlatformException(code: 'join_failed', message: 'invite expired'),
      );
      expect(msg, "Couldn't join: invite expired");
    });

    test('redacts invite payloads, bearer tokens, keys, and URL credentials', () {
      final leaked = PlatformException(
        code: 'join_failed',
        message: 'POST https://admin:supersecret@ctl.example/enroll failed for '
            'fp://join/eyJ0b2tlbiI6InNlY3JldCJ9 '
            'Bearer tok_live_987654321 '
            'auth_token=my_secret_token '
            'private_key=deadbeef '
            'key=${'ab' * 32}',
      );
      final msg = sanitizeJoinError(leaked);
      expect(msg, isNot(contains('supersecret')));
      expect(msg, isNot(contains('eyJ0b2tlbiI6InNlY3JldCJ9')));
      expect(msg, isNot(contains('tok_live_987654321')));
      expect(msg, isNot(contains('my_secret_token')));
      expect(msg, isNot(contains('deadbeef')));
      expect(msg, isNot(contains('ab' * 16)));
      expect(msg, isNot(contains(r'$1')));
      expect(msg, contains('https://[redacted]@ctl.example/enroll'));
      expect(msg, startsWith("Couldn't join: "));
    });

    test('falls back cleanly on empty error', () {
      final msg = sanitizeJoinError(PlatformException(code: '', message: '   '));
      expect(msg, "Couldn't join — check the invite and your connection, then retry");
    });
  });
}
