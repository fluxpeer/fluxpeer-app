import 'package:flutter_test/flutter_test.dart';
import 'package:fluxpeer/common/update_service.dart';

void main() {
  test('UpdateService.isNewer compares SemVer and beta prereleases', () {
    expect(UpdateService.isNewer('0.9.0-beta.2', '0.9.0-beta.3'), isTrue);
    expect(UpdateService.isNewer('0.9.0-beta.2', '0.9.0-beta.10'), isTrue);
    expect(UpdateService.isNewer('0.9.0-beta.2', '0.9.0'), isTrue);
    expect(UpdateService.isNewer('0.9.0', '0.9.1'), isTrue);
    expect(UpdateService.isNewer('0.9.0-beta.2', '0.9.0-beta.2'), isFalse);
    expect(UpdateService.isNewer('0.9.0-beta.3', '0.9.0-beta.2'), isFalse);
    expect(UpdateService.isNewer('0.9.0', '0.9.0-beta.9'), isFalse);
  });
}
