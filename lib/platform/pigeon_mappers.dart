import 'device_platform.dart';
import 'pigeon/doros_platform.g.dart';

/// Pigeon DTO → 플랫폼 모델 변환 (platform 층 내부 전용)
extension CapabilitiesDtoX on CapabilitiesDto {
  PlatformCapabilities toModel() => PlatformCapabilities(
        deviceTzControl: deviceTzControl,
        platform: platform,
        flavor: flavor,
      );
}

extension DeviceTzDtoX on DeviceTzDto {
  DeviceTz toModel() => DeviceTz(
        zoneId: zoneId,
        offsetMinutes: offsetMinutes,
        autoTimeZone: autoTimeZone,
      );
}

extension ControlStatusDtoX on ControlStatusDto {
  ControlStatus toModel() => ControlStatus(
        phase: switch (phase) {
          ControlPhaseDto.idle => ControlPhase.idle,
          ControlPhaseDto.connecting => ControlPhase.connecting,
          ControlPhaseDto.needsPairing => ControlPhase.needsPairing,
          ControlPhaseDto.ready => ControlPhase.ready,
          ControlPhaseDto.waiting => ControlPhase.waiting,
          ControlPhaseDto.failed => ControlPhase.failed,
        },
        supported: supported,
        via: via,
        viaLoopback: viaLoopback,
        message: message,
        wifiConnected: wifiConnected,
        pendingZoneId: pendingZoneId,
        autoReconnect: autoReconnect,
        noWifiMode: noWifiMode,
        secureSettingsGranted: secureSettingsGranted,
        everConnected: everConnected,
        wirelessDebuggingEnabled: wirelessDebuggingEnabled,
        deviceOwner: deviceOwner,
        lastApplyOk: lastApplyOk,
        lastApplyMessage: lastApplyMessage,
      );
}

extension ApplyResultDtoX on ApplyResultDto {
  ApplyResult toModel() => ApplyResult(
        ok: ok,
        waiting: waiting,
        message: message,
        logLines: List.unmodifiable(logLines),
      );
}
