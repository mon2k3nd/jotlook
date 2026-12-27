# JOTLOOK V2.0 — DATABASE & MIGRATION SPECIFICATION (`V2_DATABASE.md`)

> **Engine:** SQLite (`sqflite`) · **Schema Version hiện tại:** **`7`** · **File nguồn:** [jotlook_database.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/data/db/jotlook_database.dart)

## 1. Lược đồ 10 Bảng Schema v7

```mermaid
erDiagram
    spaces ||--o{ space_moments : links
    moments ||--o{ space_moments : belongs_to
    journeys ||--o{ moments : categorizes
    memory_chains ||--o{ memory_chain_items : contains
    moments ||--o{ memory_chain_items : linked_in
    moments ||--o{ memory_reflections : reflects_on

    moments {
        TEXT id PK
        INTEGER created_at
        TEXT local_date
        TEXT image_path
        TEXT thumb_path
        TEXT audio_path
        TEXT video_path
        INTEGER unlock_at
        INTEGER deleted_at
        INTEGER is_favorite
        INTEGER mood_level
        TEXT dna_json
        REAL audio_rms
        REAL audio_centroid
        REAL blur_score
        TEXT perceptual_hash
        TEXT ocr_text
        INTEGER updated_at
    }
    memory_chains {
        TEXT id PK
        TEXT name
        TEXT description
        TEXT cover_moment_id
        TEXT space_id
        INTEGER sort_order
    }
    memory_fusions {
        TEXT id PK
        TEXT kind
        TEXT title
        TEXT moment_ids_json
        TEXT linked_chain_id
        INTEGER undone_at
    }
    backup_records {
        TEXT id PK
        TEXT kind
        TEXT base_backup_id
        TEXT file_name
        INTEGER moment_count
        TEXT checksum_sha256
        INTEGER encrypted
        INTEGER verified
    }
```

## 2. Đường Nâng Cấp Phi Phá Hủy (`v1 → v5 → v6 → v7`)
- **Tuyệt đối không dùng destructive migration**: `runMigrations` kiểm tra `PRAGMA table_info` trước từng cột (`_addColumnIfMissing`) và dùng `CREATE TABLE IF NOT EXISTS` / `CREATE INDEX IF NOT EXISTS`.
- **v5 → v6:** Thêm cột Thùng rác (`deleted_at`), `is_favorite`, `mood_level`, `focal_x/y`, `hide_from_memories`, bảng `spaces`, `space_moments` (M:N), `pending_writes`, backfill 100% kỷ niệm cũ vào `space_default`.
- **v6 → v7:** Thêm cột Memory DNA (`dna_json`), đặc trưng âm thanh (`audio_rms`, `audio_centroid`), phân tích cục bộ (`blur_score`, `perceptual_hash`, `ocr_text`), chỉ mục tổng hợp `idx_moments_active_created ON moments(deleted_at, created_at DESC)` (hỗ trợ phân trang keyset cursor `O(log N)` đạt `1 ms` trên 50.000 bản ghi), và 5 bảng V2 (`memory_chains`, `memory_chain_items`, `memory_fusions`, `memory_reflections`, `backup_records`).
- **Tính toàn vẹn tham chiếu (`PRAGMA foreign_keys = ON`):**
  - Xóa `memory_chains` chỉ cascade xóa hàng liên kết trong `memory_chain_items` — **không bao giờ xóa `moments` hay tệp media gốc** (kiểm chứng bởi T26).
  - Xóa `backup_records` dạng `full` bị chặn bởi `deleteBackupRecordSafe` khi vẫn còn bản `incremental` tham chiếu `base_backup_id` (kiểm chứng bởi T34).
- **Chứng minh hồi quy:** Đã chạy test tự động nâng trực tiếp từ cơ sở dữ liệu v5 giả lập chứa âm thanh 4.5s + ảnh niêm phong + blob cũ lên v7 và chạy lại migration 2 lần liên tiếp (T02 & T44: **Đạt**).
