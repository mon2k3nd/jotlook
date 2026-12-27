# JOTLOOK V2.0 — FULL PROJECT AUDIT (`V2_AUDIT.md`)

> **Ngày kiểm toán:** 2026-12-23 · **Môi trường:** Windows (PowerShell 5.1), Flutter `3.50.0` (stable), Dart `3.14.0` · **Trạng thái Git:** Không có `.git` trong workspace (tôn trọng nguyên trạng).

## 1. Tổng quan Kiến trúc & Ngăn xếp Thực tế
- **Framework:** Flutter `3.50.0` / Dart `3.14.0`, `material_ui: ^1.1.0`, `flutter_riverpod: ^3.5.0`, `lucide_icons_flutter: ^4.0.5`.
- **Database:** SQLite (`sqflite: ^2.4.8`) nâng cấp phi phá hủy lên **Schema v7** (10 bảng: `journeys`, `moments`, `spaces`, `space_moments`, `pending_writes`, `memory_chains`, `memory_chain_items`, `memory_fusions`, `memory_reflections`, `backup_records`).
- **Media & Camera:** Android Kotlin CameraX `1.5.3` + MediaCodec + `JotlookNativeVideoView.kt`; iOS Flutter `camera` + Swift `JotlookAudioBridge.swift` & `AppDelegate.swift` (đã viết code, chưa biên dịch Xcode trên macOS).
- **Bảo mật & Sao lưu:** `cryptography: ^2.9.0` (PBKDF2-HMAC-SHA256 100k vòng + AES-GCM-256 cho `.jlbak` & `.jotlook`), `local_auth: ^3.0.4`, `archive: ^4.7.1`, `FLAG_SECURE` Android & privacy blur overlay iOS.
- **Xuất ấn phẩm:** `pdf: ^3.14.0` (Memory Book A4/A5, 8 chủ đề, dọc/ngang, mục lục theo tháng), PNG high-DPI (`RepaintBoundary`), MP4 trên thiết bị (`VideoExportService`).
- **Kiểm toán Zero-Backend:** **0 VNĐ/tháng** chi phí hạ tầng. Không có Firebase, Supabase, AWS, Cloudinary, Google Maps API trả phí, OpenAI/Gemini API, Ads SDK hay Analytics/Tracking SDK trong `pubspec.yaml`.

## 2. Trạng thái Hệ thống theo Module (Android vs iOS)
| Module | Android | iOS | Ghi chú |
|---|---|---|---|
| Camera Giọt Nước Sống + LIVE 3s + Ghi âm 5s | IMPLEMENTED (cần test máy thật) | IMPLEMENTED BUT NOT VERIFIED (cần Mac/Xcode) | CameraX 1.5.3 Android; AVFoundation Swift bridge iOS |
| SQLite Schema v7 & Migration v5→v7 | COMPLETED AND VERIFIED | COMPLETED AND VERIFIED (Dart/SQLite chung) | Xác minh idempotent qua T02, T44 |
| Memory DNA Engine | COMPLETED AND VERIFIED | COMPLETED AND VERIFIED (Dart chung) | FNV-1a seed + closed bounded spline + CIELAB ΔE (T22) |
| Memory Protection & Incremental Backup | COMPLETED AND VERIFIED | COMPLETED AND VERIFIED (Dart chung) | `.jlbak` AES-GCM-256 + lineage guard (T10, T11, T34, T35) |
| Jotlook Capsule (`.jotlook`) | COMPLETED AND VERIFIED | IMPLEMENTED (Info.plist UTI sẵn, chờ Xcode) | Export/Preview/Encrypt/Import Android↔iOS (T30, T31) |
| Memory Ocean, Echo, Chains, Fusion, Time Window, Sound Before Sight, Living Wallpaper, Life Museum | COMPLETED AND VERIFIED (Logic/Widget) | IMPLEMENTED (Dart/UI chung, chờ Xcode) | Kiểm thử tự động qua T23–T32, T42 |
| On-Device Intelligence (Blur, dHash, Smart Cover, Smart Recap) | COMPLETED AND VERIFIED | COMPLETED AND VERIFIED (Dart thuần) | 100% cục bộ không model ngoài (T33) |
| Pro Lifetime Monetization Adapter | IMPLEMENTED (Sandbox Verified, chờ Play Console) | IMPLEMENTED (Sandbox Verified, chờ StoreKit) | Chặn mở khóa Pro giả ở Release (T17, T21, T40) |
