import 'package:mobile/platform/biometrics.dart';
import 'package:mobile/platform/device_window.dart';

/// A phone whose uptime the test moves by hand.
class FakeDevice implements DeviceWindow {
  Duration uptime = const Duration(hours: 1);
  final secure = <bool>[];

  @override
  Future<void> setSecure(bool value) async => secure.add(value);

  @override
  Future<Duration> sinceBoot() async => uptime;
}

class FakeBiometrics implements Biometrics {
  bool enrolled = true;
  bool succeeds = false;
  int prompts = 0;

  @override
  Future<bool> isAvailable() async => enrolled;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return succeeds;
  }
}
