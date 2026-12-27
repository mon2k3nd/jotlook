import 'dart:io';

import 'package:flutter/foundation.dart';

/// V3.0 Section 18 — Local Feature Lifecycle Status (ZERO remote config).
enum LocalFeatureStatus {
  supported,
  unsupported,
  disabled,
  experimental,
  enabled,
  requiresOptionalResources,
  requiresProEntitlement,
}

enum JotlookV3FeatureId {
  advancedGraphicsEngine,
  memoryGalaxy3d,
  livingDepthPhotos,
  memoryConstellations,
  memoryIntelligenceStandard,
  memoryIntelligenceAdvanced,
  cinematicDirector,
  memoryWeather,
  timeMachine,
  memorySoundscape,
  parallelMemories,
  memoryEvolution,
  memoryFingerprint,
  offlineDeviceTransfer,
  livingWidgets,
  memoryVault,
  studioPro,
}

/// Detected local hardware & OS capability snapshot (100% on-device).
@immutable
class DeviceCapabilityProfile {
  const DeviceCapabilityProfile({
    required this.platformName,
    required this.supportsHardwareCanvas,
    required this.supportsRuntimeShaders,
    required this.supportsLocalSocketTransfer,
    required this.supportsNativeVideoExport,
    required this.supportsNativeLiveWidgets,
    required this.isLowMemoryDevice,
    required this.processorCount,
  });

  final String platformName;
  final bool supportsHardwareCanvas;
  final bool supportsRuntimeShaders;
  final bool supportsLocalSocketTransfer;
  final bool supportsNativeVideoExport;
  final bool supportsNativeLiveWidgets;
  final bool isLowMemoryDevice;
  final int processorCount;

  static DeviceCapabilityProfile detect({
    bool? lowMemoryOverride,
    String? platformOverride,
  }) {
    final plat = platformOverride ??
        (Platform.isAndroid
            ? 'android'
            : (Platform.isIOS ? 'ios' : Platform.operatingSystem));
    final cores = Platform.numberOfProcessors;
    final lowRam = lowMemoryOverride ?? (cores <= 2);
    return DeviceCapabilityProfile(
      platformName: plat,
      supportsHardwareCanvas: true,
      supportsRuntimeShaders: plat == 'android' || plat == 'ios',
      supportsLocalSocketTransfer:
          plat == 'android' || plat == 'ios' || plat == 'windows' || plat == 'macos' || plat == 'linux',
      supportsNativeVideoExport: plat == 'android',
      supportsNativeLiveWidgets: plat == 'android',
      isLowMemoryDevice: lowRam,
      processorCount: cores,
    );
  }
}

@immutable
class FeatureDescriptor {
  const FeatureDescriptor({
    required this.id,
    required this.viName,
    required this.enName,
    required this.status,
    this.isExperimental = false,
    this.fallbackNote = '',
  });

  final JotlookV3FeatureId id;
  final String viName;
  final String enName;
  final LocalFeatureStatus status;
  final bool isExperimental;
  final String fallbackNote;

  bool get isAvailable =>
      status == LocalFeatureStatus.enabled ||
      status == LocalFeatureStatus.supported ||
      status == LocalFeatureStatus.experimental;
}

/// V3.0 Section 18 — Local Feature Management Service (ZERO remote flags).
class FeatureManagementService {
  const FeatureManagementService._();

  static List<FeatureDescriptor> evaluateAll({
    DeviceCapabilityProfile? capability,
    bool advancedDisabled = false,
    bool experimentalOptIn = false,
    bool hasProEntitlement = false,
    bool enforceProGates = false,
    Map<String, bool> userOverrides = const {},
  }) {
    final cap = capability ?? DeviceCapabilityProfile.detect();

    LocalFeatureStatus resolve(
      JotlookV3FeatureId id, {
      required bool deviceSupported,
      bool experimental = false,
      bool optionalResource = false,
      bool proFeature = false,
    }) {
      if (!deviceSupported) return LocalFeatureStatus.unsupported;
      final override = userOverrides[id.name];
      if (override == false) return LocalFeatureStatus.disabled;
      if (advancedDisabled && id != JotlookV3FeatureId.memoryIntelligenceStandard && id != JotlookV3FeatureId.memoryVault) {
        return LocalFeatureStatus.disabled;
      }
      if (proFeature && enforceProGates && !hasProEntitlement) {
        return LocalFeatureStatus.requiresProEntitlement;
      }
      if (experimental && !experimentalOptIn && override != true) {
        return LocalFeatureStatus.experimental;
      }
      if (optionalResource) {
        return LocalFeatureStatus.requiresOptionalResources;
      }
      return LocalFeatureStatus.enabled;
    }

    return [
      FeatureDescriptor(
        id: JotlookV3FeatureId.advancedGraphicsEngine,
        viName: 'Đồ họa Hữu cơ Nâng cao',
        enName: 'Advanced Graphics Engine',
        status: resolve(
          JotlookV3FeatureId.advancedGraphicsEngine,
          deviceSupported: cap.supportsHardwareCanvas,
        ),
        fallbackNote: '2D Canvas fallback',
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memoryGalaxy3d,
        viName: 'Thiên Hà Ký Ức 3D (Tạm hoãn)',
        enName: 'Memory Galaxy 3D (Deferred)',
        status: LocalFeatureStatus.disabled,
        fallbackNote: 'Deferred by Official Directive — use 2D Memory Ocean',
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.livingDepthPhotos,
        viName: 'Ảnh Chiều Sâu Sống',
        enName: 'Living Depth Photos',
        status: resolve(
          JotlookV3FeatureId.livingDepthPhotos,
          deviceSupported: cap.supportsHardwareCanvas && !cap.isLowMemoryDevice,
          experimental: true,
        ),
        isExperimental: true,
        fallbackNote: 'P2 optional — lightweight 2.5D parallax fallback',
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memoryConstellations,
        viName: 'Chòm Sao Ký Ức',
        enName: 'Memory Constellations',
        status: resolve(
          JotlookV3FeatureId.memoryConstellations,
          deviceSupported: true,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memoryIntelligenceStandard,
        viName: 'Tìm kiếm Thông minh (Tiêu chuẩn)',
        enName: 'Memory Intelligence (Standard)',
        status: resolve(
          JotlookV3FeatureId.memoryIntelligenceStandard,
          deviceSupported: true,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memoryIntelligenceAdvanced,
        viName: 'Tìm kiếm Ngữ nghĩa Cục bộ',
        enName: 'On-Device Semantic Vector Index',
        status: resolve(
          JotlookV3FeatureId.memoryIntelligenceAdvanced,
          deviceSupported: !cap.isLowMemoryDevice,
        ),
        fallbackNote: 'Automatic fallback to Standard Search',
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.cinematicDirector,
        viName: 'Đạo diễn Điện ảnh',
        enName: 'Cinematic Director',
        status: resolve(
          JotlookV3FeatureId.cinematicDirector,
          deviceSupported: true,
          proFeature: true,
        ),
        fallbackNote: cap.supportsNativeVideoExport
            ? 'Hardware MP4 + Storyboard'
            : 'Storyboard preview + Printable PDF',
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memoryWeather,
        viName: 'Khí quyển Ký ức (Tạm hoãn)',
        enName: 'Memory Weather (Deferred)',
        status: LocalFeatureStatus.disabled,
        fallbackNote: 'Deferred by Official Product Directive',
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.timeMachine,
        viName: 'Cỗ Máy Thời Gian',
        enName: 'Time Machine',
        status: resolve(
          JotlookV3FeatureId.timeMachine,
          deviceSupported: true,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memorySoundscape,
        viName: 'Bản Giao Hưởng Âm Thanh',
        enName: 'Memory Soundscape',
        status: resolve(
          JotlookV3FeatureId.memorySoundscape,
          deviceSupported: true,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.parallelMemories,
        viName: 'Ký Ức Song Song',
        enName: 'Parallel Memories',
        status: resolve(
          JotlookV3FeatureId.parallelMemories,
          deviceSupported: true,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memoryEvolution,
        viName: 'Hành Trình Cột Mốc',
        enName: 'Memory Evolution',
        status: resolve(
          JotlookV3FeatureId.memoryEvolution,
          deviceSupported: true,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memoryFingerprint,
        viName: 'Dấu Ấn Ký Ức',
        enName: 'Memory Fingerprint',
        status: resolve(
          JotlookV3FeatureId.memoryFingerprint,
          deviceSupported: true,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.offlineDeviceTransfer,
        viName: 'Chuyển Máy LAN Ngoại Tuyến',
        enName: 'Offline LAN Device Transfer',
        status: resolve(
          JotlookV3FeatureId.offlineDeviceTransfer,
          deviceSupported: cap.supportsLocalSocketTransfer,
        ),
        fallbackNote: 'Encrypted .jlbak / USB / Share fallback',
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.livingWidgets,
        viName: 'Widget Sống',
        enName: 'Living Widgets',
        status: resolve(
          JotlookV3FeatureId.livingWidgets,
          deviceSupported: cap.supportsNativeLiveWidgets,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.memoryVault,
        viName: 'Két Ký Ức (Memory Vault)',
        enName: 'Memory Vault',
        status: resolve(
          JotlookV3FeatureId.memoryVault,
          deviceSupported: true,
        ),
      ),
      FeatureDescriptor(
        id: JotlookV3FeatureId.studioPro,
        viName: 'Jotlook Studio Pro',
        enName: 'Jotlook Studio Pro',
        status: resolve(
          JotlookV3FeatureId.studioPro,
          deviceSupported: true,
          proFeature: true,
        ),
      ),
    ];
  }
}
