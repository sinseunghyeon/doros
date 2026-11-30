import 'package:connectivity_plus/connectivity_plus.dart';

/// 화면용 Wi-Fi 연결 여부 (M5, `connectivity_plus`).
/// crew 네이티브의 백그라운드 적용 판단은 여전히 `WirelessAdb.wifiConnected` 를 쓴다.
abstract class WifiStatusSource {
  /// 지금 값 1회 후 바뀔 때마다
  Stream<bool> watch();
}

class ConnectivityWifiStatusSource implements WifiStatusSource {
  ConnectivityWifiStatusSource([Connectivity? connectivity])
      : _c = connectivity ?? Connectivity();

  final Connectivity _c;

  static bool _hasWifi(List<ConnectivityResult> r) =>
      r.contains(ConnectivityResult.wifi);

  @override
  Stream<bool> watch() async* {
    yield _hasWifi(await _c.checkConnectivity());
    yield* _c.onConnectivityChanged.map(_hasWifi).distinct();
  }
}

/// 테스트·미리보기용
class FakeWifiStatusSource implements WifiStatusSource {
  FakeWifiStatusSource([this.initial = true]);

  final bool initial;

  @override
  Stream<bool> watch() => Stream.value(initial);
}
