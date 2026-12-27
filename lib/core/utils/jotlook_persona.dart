import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/jotlook_theme.dart';
import 'date_utils.dart';

/// Four dedicated tactile Persona Spaces so Jotlook adapts its camera tags,
/// postage stamps, daily prompts, Time-Lock milestones, Artifact Desk header,
/// Living Film Reel, and Map copy to the user's real life.
enum JotlookPersona {
  soul,
  baby,
  pet,
  travel,
}

class PersonaTagSeed {
  const PersonaTagSeed({
    required this.id,
    required this.viName,
    required this.enName,
    required this.iconName,
    required this.sortOrder,
  });

  final String id;
  final String viName;
  final String enName;
  final String iconName;
  final int sortOrder;

  String label(bool isVi) => isVi ? viName : enName;
}

class TimeLockPreset {
  const TimeLockPreset({
    required this.shortLabel,
    required this.longLabel,
    required this.unlockDateLocal,
  });

  final String shortLabel;
  final String longLabel;
  final DateTime unlockDateLocal;

  int get unlockAtUtcMs => unlockDateLocal.toUtc().millisecondsSinceEpoch;
}

@immutable
class PersonaProfile {
  const PersonaProfile({
    this.persona = JotlookPersona.soul,
    this.onboarded = false,
    this.subjectName = '',
    this.anchorDateYmd,
  });

  final JotlookPersona persona;
  final bool onboarded;
  final String subjectName;
  final String? anchorDateYmd;

  String get trimmedName => subjectName.trim();

  DateTime? get anchorDate {
    final raw = anchorDateYmd?.trim();
    if (raw == null || raw.length < 10) return null;
    try {
      return parseLocalDate(raw);
    } catch (_) {
      return null;
    }
  }

  /// Display name fallback when user left subject name blank.
  String effectiveSubjectName(bool isVi) {
    if (trimmedName.isNotEmpty) return trimmedName;
    return switch (persona) {
      JotlookPersona.soul => isVi ? 'chính mình' : 'myself',
      JotlookPersona.baby => isVi ? 'bé yêu' : 'baby',
      JotlookPersona.pet => isVi ? 'bé cưng' : 'pet',
      JotlookPersona.travel => isVi ? 'hành trình' : 'journey',
    };
  }

  /// Computes exact baby age, days together with pet, or trip day number on
  /// [momentDate]. Returns `null` when not applicable or before anchor date.
  String? formatMilestoneForDate(
    DateTime momentDate, {
    required bool isVi,
    bool compact = false,
  }) {
    final anchor = anchorDate;
    if (anchor == null) return null;
    final aDay = DateTime(anchor.year, anchor.month, anchor.day);
    final mDay = DateTime(momentDate.year, momentDate.month, momentDate.day);
    if (mDay.isBefore(aDay)) return null;

    switch (persona) {
      case JotlookPersona.soul:
        return null;
      case JotlookPersona.baby:
        return _formatCalendarAge(aDay, mDay, isVi: isVi, compact: compact);
      case JotlookPersona.pet:
        final days = mDay.difference(aDay).inDays + 1;
        if (compact) {
          return isVi ? 'NGÀY $days' : 'DAY $days';
        }
        return trimmedName.isNotEmpty
            ? (isVi
                ? 'Ngày thứ $days cùng $trimmedName'
                : 'Day $days with $trimmedName')
            : (isVi ? 'Ngày thứ $days bên nhau' : 'Day $days together');
      case JotlookPersona.travel:
        final dayNum = mDay.difference(aDay).inDays + 1;
        if (compact) {
          return isVi ? 'NGÀY $dayNum' : 'DAY $dayNum';
        }
        return isVi ? 'Ngày $dayNum hành trình' : 'Trip Day $dayNum';
    }
  }

  static String _formatCalendarAge(
    DateTime birth,
    DateTime target, {
    required bool isVi,
    required bool compact,
  }) {
    final totalDays = target.difference(birth).inDays;
    if (totalDays < 30) {
      final d = totalDays.clamp(0, 30);
      if (compact) return isVi ? '${d}N TUỔI' : '${d}D OLD';
      return isVi ? '$d ngày tuổi' : '$d days old';
    }

    var years = target.year - birth.year;
    var months = target.month - birth.month;
    var days = target.day - birth.day;
    if (days < 0) {
      months--;
      final prevMonthLastDay =
          DateTime(target.year, target.month, 0).day;
      days += prevMonthLastDay;
    }
    if (months < 0) {
      years--;
      months += 12;
    }

    if (years <= 0) {
      if (compact) {
        return isVi ? '$months THÁNG' : '$months MO';
      }
      if (days == 0) {
        return isVi ? '$months tháng tròn' : '$months mo old';
      }
      return isVi ? '$months tháng $days ngày' : '$months mo ${days}d';
    }

    if (compact) {
      return months == 0
          ? (isVi ? '$years TUỔI' : '${years}Y OLD')
          : (isVi ? '${years}T ${months}TH' : '${years}Y ${months}M');
    }
    if (months == 0) {
      return isVi ? '$years tuổi tròn' : '$years yrs old';
    }
    return isVi ? '$years tuổi $months tháng' : '$years yr $months mo';
  }

  /// Tailored 3-step Time-Lock presets for the crimson wax-seal envelope!
  /// For Baby mode with birthday set, automatically calculates the child's
  /// upcoming milestone birthdays (e.g., 3rd, 6th, 18th birthday at 09:00)!
  List<TimeLockPreset> timeLockPresets(DateTime now, {required bool isVi}) {
    final today = DateTime(now.year, now.month, now.day);
    switch (persona) {
      case JotlookPersona.baby:
        final bday = anchorDate;
        if (bday != null) {
          final candidates = <int>[1, 3, 6, 10, 15, 18];
          final upcoming = <TimeLockPreset>[];
          for (final age in candidates) {
            final dt = DateTime(bday.year + age, bday.month, bday.day, 9, 0);
            if (dt.isAfter(now)) {
              upcoming.add(
                TimeLockPreset(
                  shortLabel: isVi ? 'SN ${age}T' : '${age}Y BDAY',
                  longLabel: isVi
                      ? 'Sinh nhật $age tuổi (${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year})'
                      : '${age}th birthday (${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')})',
                  unlockDateLocal: dt,
                ),
              );
            }
          }
          if (upcoming.length >= 3) {
            // Favor early milestone + mid childhood + iconic 18th birthday!
            final first = upcoming.first;
            final last = upcoming.last;
            final mid = upcoming[upcoming.length ~/ 2];
            if (mid.shortLabel != first.shortLabel &&
                mid.shortLabel != last.shortLabel) {
              return [first, mid, last];
            }
            return upcoming.take(3).toList();
          }
          if (upcoming.isNotEmpty) {
            return upcoming;
          }
        }
        return [
          TimeLockPreset(
            shortLabel: '1Y',
            longLabel: isVi ? '1 năm sau' : 'In 1 year',
            unlockDateLocal: DateTime(today.year + 1, today.month, today.day, 9),
          ),
          TimeLockPreset(
            shortLabel: '3Y',
            longLabel: isVi ? '3 năm sau' : 'In 3 years',
            unlockDateLocal: DateTime(today.year + 3, today.month, today.day, 9),
          ),
          TimeLockPreset(
            shortLabel: '10Y',
            longLabel: isVi ? '10 năm sau' : 'In 10 years',
            unlockDateLocal:
                DateTime(today.year + 10, today.month, today.day, 9),
          ),
        ];

      case JotlookPersona.pet:
        final anchor = anchorDate;
        DateTime? nextAnniv;
        if (anchor != null) {
          var anniv = DateTime(today.year, anchor.month, anchor.day, 9);
          if (!anniv.isAfter(now)) {
            anniv = DateTime(today.year + 1, anchor.month, anchor.day, 9);
          }
          nextAnniv = anniv;
        }
        return [
          TimeLockPreset(
            shortLabel: '1M',
            longLabel: isVi ? '1 tháng sau' : 'In 1 month',
            unlockDateLocal: DateTime(today.year, today.month + 1, today.day, 9),
          ),
          TimeLockPreset(
            shortLabel: '1Y',
            longLabel: isVi ? '1 năm sau' : 'In 1 year',
            unlockDateLocal: DateTime(today.year + 1, today.month, today.day, 9),
          ),
          if (nextAnniv != null)
            TimeLockPreset(
              shortLabel: isVi ? 'Kỷ niệm' : 'Anniv.',
              longLabel: isVi
                  ? 'Ngày kỷ niệm đón ${effectiveSubjectName(true)}'
                  : 'Gotcha Day anniversary',
              unlockDateLocal: nextAnniv,
            )
          else
            TimeLockPreset(
              shortLabel: '3Y',
              longLabel: isVi ? '3 năm sau' : 'In 3 years',
              unlockDateLocal:
                  DateTime(today.year + 3, today.month, today.day, 9),
            ),
        ];

      case JotlookPersona.travel:
        return [
          TimeLockPreset(
            shortLabel: '1M',
            longLabel: isVi ? 'Sau chuyến đi (1 tháng)' : 'After the trip (1M)',
            unlockDateLocal: DateTime(today.year, today.month + 1, today.day, 9),
          ),
          TimeLockPreset(
            shortLabel: '1Y',
            longLabel: isVi ? 'Nhớ lại sau 1 năm' : '1 year throwback',
            unlockDateLocal: DateTime(today.year + 1, today.month, today.day, 9),
          ),
          TimeLockPreset(
            shortLabel: '3Y',
            longLabel: isVi ? 'Kỷ niệm 3 năm' : '3 years later',
            unlockDateLocal: DateTime(today.year + 3, today.month, today.day, 9),
          ),
        ];

      case JotlookPersona.soul:
        return [
          TimeLockPreset(
            shortLabel: '1M',
            longLabel: isVi ? '1 tháng sau' : 'In 1 month',
            unlockDateLocal: DateTime(today.year, today.month + 1, today.day, 9),
          ),
          TimeLockPreset(
            shortLabel: '6M',
            longLabel: isVi ? '6 tháng sau' : 'In 6 months',
            unlockDateLocal: DateTime(today.year, today.month + 6, today.day, 9),
          ),
          TimeLockPreset(
            shortLabel: '1Y',
            longLabel: isVi ? '1 năm sau' : 'In 1 year',
            unlockDateLocal: DateTime(today.year + 1, today.month, today.day, 9),
          ),
        ];
    }
  }

  /// Dynamic desk identity title personalized with the subject name.
  String deskBannerTitle(bool isVi) {
    final name = trimmedName;
    return switch (persona) {
      JotlookPersona.soul => name.isNotEmpty
          ? (isVi ? 'Phòng tối của $name' : "$name's Private Room")
          : (isVi ? 'Phòng tối riêng tư' : 'Private Quiet Room'),
      JotlookPersona.baby => name.isNotEmpty
          ? (isVi ? 'Hộp tuổi thơ của $name' : "$name's Childhood Box")
          : (isVi ? 'Hộp kỷ vật tuổi thơ' : 'Childhood Capsule'),
      JotlookPersona.pet => name.isNotEmpty
          ? (isVi ? 'Nhật ký cùng $name' : 'Life with $name')
          : (isVi ? 'Nhật ký cùng Boss' : 'Pet Life Journal'),
      JotlookPersona.travel => name.isNotEmpty
          ? (isVi ? 'Hộ chiếu · $name' : 'Passport · $name')
          : (isVi ? 'Hộ chiếu kỷ vật' : 'Living Travel Passport'),
    };
  }

  String reelTitle(bool isVi) {
    final name = trimmedName;
    return switch (persona) {
      JotlookPersona.soul =>
        isVi ? 'Phát Cuộn Phim Chữa Lành' : 'Play Quiet Living Reel',
      JotlookPersona.baby => name.isNotEmpty
          ? (isVi ? 'Hành Trình Lớn Lên Của $name' : "$name's Growing Up Reel")
          : (isVi ? 'Phim Lớn Lên Tuổi Thơ' : 'Growing Up Film Reel'),
      JotlookPersona.pet => name.isNotEmpty
          ? (isVi ? 'Cuộn Phim Tấu Hài Của $name' : "$name's Living Reel")
          : (isVi ? 'Cuộn Phim Sống Cùng Boss' : 'Pet Living Film Reel'),
      JotlookPersona.travel =>
        isVi ? 'Phát Phim Hành Trình 35mm' : 'Play 35mm Travel Reel',
    };
  }

  String emptyHeadline(bool isVi) {
    final name = effectiveSubjectName(isVi);
    return switch (persona) {
      JotlookPersona.soul => isVi
          ? 'Không gian yên tĩnh của riêng bạn'
          : 'A quiet room for only yourself',
      JotlookPersona.baby => isVi
          ? 'Lưu giữ tuổi thơ của $name từ hôm nay'
          : "Keep $name's childhood safe offline",
      JotlookPersona.pet => isVi
          ? 'Bắt đầu nhật ký trọn đời cùng $name'
          : 'Start a lifetime journal with $name',
      JotlookPersona.travel => isVi
          ? 'Trang đầu tiên của cuốn hộ chiếu sống'
          : 'First page of your living passport',
    };
  }

  String emptySubtitle(bool isVi) {
    return switch (persona) {
      JotlookPersona.soul => isVi
          ? 'Không cần gõ chữ dài. Chạm 1 lần quay 3 giây không gian quanh mình, không mạng xã hội, không ai phán xét.'
          : 'No long journaling needed. 1 tap captures 3 seconds of your real space, 100% private and offline.',
      JotlookPersona.baby => isVi
          ? '1 chạm bắt trọn tiếng cười và lần đầu tiên của con, tự đóng dấu tuổi lên từng tem, khóa sáp đỏ gửi sinh nhật 18 tuổi.'
          : "1 tap saves giggles & firsts, auto-stamps your child's exact age, and wax-seals letters for their 18th birthday.",
      JotlookPersona.pet => isVi
          ? '1 chạm quay 3 giây trò ngố của boss kèm tiếng gừ gừ/sủa, gom thành cuộn phim 35mm và bản đồ đi dạo.'
          : '1 tap catches 3 seconds of silly habits and purrs, building a 35mm reel and a walkies map.',
      JotlookPersona.travel => isVi
          ? 'Quay 3 giây nhịp phố và âm thanh địa phương, tự đóng dấu hộ chiếu kèm địa danh & quãng đường 100% offline.'
          : 'Capture 3s street sights & sounds with auto passport stamps, place marks, and distance tracking 100% offline.',
    };
  }

  String emptyCta(bool isVi) {
    return switch (persona) {
      JotlookPersona.soul =>
        isVi ? 'Quay 3 giây bình yên đầu tiên' : 'Capture first 3s quiet clip',
      JotlookPersona.baby =>
        isVi ? 'Quay khoảnh khắc đầu tiên của bé' : 'Capture first baby clip',
      JotlookPersona.pet =>
        isVi ? 'Quay clip 3 giây đầu tiên của boss' : 'Capture first pet clip',
      JotlookPersona.travel =>
        isVi ? 'Đóng con tem hành trình đầu tiên' : 'Stamp your first place',
    };
  }

  String mosaicHeading(bool isVi) {
    return switch (persona) {
      JotlookPersona.soul =>
        isVi ? 'BẢNG MÀU CẢM XÚC CẢ NĂM' : 'YEAR IN EMOTION & COLOR',
      JotlookPersona.baby =>
        isVi ? 'BẢNG MÀU TUỔI THƠ' : 'YEAR OF CHILDHOOD COLORS',
      JotlookPersona.pet =>
        isVi ? '365 NGÀY BÊN BOSS' : '365 DAYS TOGETHER',
      JotlookPersona.travel =>
        isVi ? 'BẢNG MÀU NHỮNG CHUYẾN ĐI' : 'YEAR OF PLACES & COLOR',
    };
  }

  String mapTitle(bool isVi) {
    final name = trimmedName;
    return switch (persona) {
      JotlookPersona.soul => isVi ? 'Dấu chân' : 'Footprints',
      JotlookPersona.baby =>
        name.isNotEmpty && isVi ? 'Nơi $name từng qua' : (isVi ? 'Bản đồ' : 'Map'),
      JotlookPersona.pet =>
        name.isNotEmpty && isVi ? 'Lãnh thổ $name' : (isVi ? 'Lãnh thổ' : 'Territory'),
      JotlookPersona.travel => isVi ? 'Hành trình' : 'Passport Map',
    };
  }

  PersonaProfile copyWith({
    JotlookPersona? persona,
    bool? onboarded,
    String? subjectName,
    String? anchorDateYmd,
    bool clearAnchorDate = false,
  }) {
    return PersonaProfile(
      persona: persona ?? this.persona,
      onboarded: onboarded ?? this.onboarded,
      subjectName: subjectName ?? this.subjectName,
      anchorDateYmd:
          clearAnchorDate ? null : (anchorDateYmd ?? this.anchorDateYmd),
    );
  }
}

extension JotlookPersonaX on JotlookPersona {
  static JotlookPersona fromKey(String? key) {
    for (final p in JotlookPersona.values) {
      if (p.name == key) return p;
    }
    return JotlookPersona.soul;
  }

  /// Unified Lucide functional icon (replaces emoji in all UI surfaces).
  IconData get icon => switch (this) {
        JotlookPersona.soul => LucideIcons.moonStar,
        JotlookPersona.baby => LucideIcons.baby,
        JotlookPersona.pet => LucideIcons.pawPrint,
        JotlookPersona.travel => LucideIcons.compass,
      };

  /// Kept strictly for legacy metadata serialization compatibility; never render as functional UI icon.
  String get emoji => switch (this) {
        JotlookPersona.soul => '🕯️',
        JotlookPersona.baby => '🍼',
        JotlookPersona.pet => '🐾',
        JotlookPersona.travel => '🧭',
      };

  /// Unified precision brand accent (`#FF2D22`) across all spaces so every
  /// screen speaks one unmistakable visual identity.
  Color get accentColor => JotlookBrandTokens.brandPrimary;

  String title(bool isVi) => switch (this) {
        JotlookPersona.soul => isVi ? 'Nội tâm & Chữa lành' : 'Quiet Self',
        JotlookPersona.baby => isVi ? 'Con nhỏ (0–6 tuổi)' : 'Baby & Childhood',
        JotlookPersona.pet => isVi ? 'Thú cưng (Chó / Mèo)' : 'Pet Keepsake',
        JotlookPersona.travel => isVi ? 'Xê dịch & Khám phá' : 'Travel Passport',
      };

  String shortBadge(bool isVi) => switch (this) {
        JotlookPersona.soul => isVi ? 'Phòng tối' : 'Quiet Room',
        JotlookPersona.baby => isVi ? 'Tuổi thơ' : 'Childhood',
        JotlookPersona.pet => isVi ? 'Cùng Boss' : 'Pet Life',
        JotlookPersona.travel => isVi ? 'Hộ chiếu' : 'Passport',
      };

  String tagline(bool isVi) => switch (this) {
        JotlookPersona.soul => isVi
            ? 'Nhật ký không cần gõ chữ · 100% riêng tư offline · Sáp đỏ gửi tương lai'
            : 'No typing needed · 100% private offline · Wax-sealed future letters',
        JotlookPersona.baby => isVi
            ? 'Tự đóng dấu tuổi con từng ngày · Clip tiếng cười 3s · Khóa gửi sinh nhật 18T'
            : 'Auto age stamps · 3s giggles & firsts · Sealed for their 18th birthday',
        JotlookPersona.pet => isVi
            ? 'Đếm ngày bên nhau · Bắt trọn clip tấu hài 3s · Bản đồ lãnh thổ đi dạo'
            : 'Days-together stamps · 3s silly moments · Walkies territory map',
        JotlookPersona.travel => isVi
            ? 'Tem hộ chiếu địa danh · Âm thanh phố 3s · Tính km hành trình offline'
            : 'Location passport stamps · 3s street sound · Offline distance log',
      };

  String subjectFieldLabel(bool isVi) => switch (this) {
        JotlookPersona.soul => isVi ? 'Tên gọi thân mật (tùy chọn)' : 'Your nickname (optional)',
        JotlookPersona.baby => isVi ? 'Tên ở nhà của bé (VD: Bơ, Mít)' : "Child's name (e.g. Leo)",
        JotlookPersona.pet => isVi ? 'Tên thú cưng (VD: Miu, Đậu)' : "Pet's name (e.g. Mochi)",
        JotlookPersona.travel => isVi ? 'Tên cuốn hộ chiếu / Chuyến đi' : 'Passport or trip title',
      };

  String anchorDateLabel(bool isVi) => switch (this) {
        JotlookPersona.soul => isVi ? 'Ngày bắt đầu (tùy chọn)' : 'Start date (optional)',
        JotlookPersona.baby => isVi ? 'Ngày sinh của bé (để tự tính tuổi)' : "Child's birthday (for age stamps)",
        JotlookPersona.pet => isVi ? 'Ngày sinh / Ngày đón bé về nhà' : 'Birthday or Gotcha Day',
        JotlookPersona.travel => isVi ? 'Ngày khởi hành (tùy chọn)' : 'Departure date (optional)',
      };

  bool get showsAnchorDatePicker => this != JotlookPersona.soul;

  /// All 4 tailored Camera tags for this Persona Space.
  List<PersonaTagSeed> get tagSeeds => switch (this) {
        JotlookPersona.soul => const [
            PersonaTagSeed(
              id: 'persona_soul_peace',
              viName: 'Bình yên',
              enName: 'Peace',
              iconName: '3d:🌿',
              sortOrder: 0,
            ),
            PersonaTagSeed(
              id: 'persona_soul_grateful',
              viName: 'Biết ơn',
              enName: 'Grateful',
              iconName: '3d:✨',
              sortOrder: 1,
            ),
            PersonaTagSeed(
              id: 'persona_soul_quiet',
              viName: 'Lặng lẽ',
              enName: 'Quiet',
              iconName: '3d:🌙',
              sortOrder: 2,
            ),
            PersonaTagSeed(
              id: 'persona_soul_alive',
              viName: 'Rực rỡ',
              enName: 'Alive',
              iconName: '3d:🔥',
              sortOrder: 3,
            ),
          ],
        JotlookPersona.baby => const [
            PersonaTagSeed(
              id: 'persona_baby_first',
              viName: 'Lần đầu tiên',
              enName: 'First Time',
              iconName: '3d:🌟',
              sortOrder: 0,
            ),
            PersonaTagSeed(
              id: 'persona_baby_voice',
              viName: 'Tiếng bi bô',
              enName: 'First Words',
              iconName: '3d:🧸',
              sortOrder: 1,
            ),
            PersonaTagSeed(
              id: 'persona_baby_daily',
              viName: 'Thường ngày',
              enName: 'Everyday',
              iconName: '3d:🍼',
              sortOrder: 2,
            ),
            PersonaTagSeed(
              id: 'persona_baby_letter',
              viName: 'Thư gửi con',
              enName: 'For Future',
              iconName: '3d:💌',
              sortOrder: 3,
            ),
          ],
        JotlookPersona.pet => const [
            PersonaTagSeed(
              id: 'persona_pet_silly',
              viName: 'Tấu hài',
              enName: 'Silly',
              iconName: '3d:🐾',
              sortOrder: 0,
            ),
            PersonaTagSeed(
              id: 'persona_pet_nap',
              viName: 'Ngủ nướng',
              enName: 'Napping',
              iconName: '3d:💤',
              sortOrder: 1,
            ),
            PersonaTagSeed(
              id: 'persona_pet_yummy',
              viName: 'Ăn ngon',
              enName: 'Yummy',
              iconName: '3d:🦴',
              sortOrder: 2,
            ),
            PersonaTagSeed(
              id: 'persona_pet_walk',
              viName: 'Đi dạo',
              enName: 'Walkies',
              iconName: '3d:🌳',
              sortOrder: 3,
            ),
          ],
        JotlookPersona.travel => const [
            PersonaTagSeed(
              id: 'persona_travel_food',
              viName: 'Quán ngon',
              enName: 'Local Food',
              iconName: '3d:🍜',
              sortOrder: 0,
            ),
            PersonaTagSeed(
              id: 'persona_travel_scenic',
              viName: 'Góc đẹp',
              enName: 'Scenic',
              iconName: '3d:🏔️',
              sortOrder: 1,
            ),
            PersonaTagSeed(
              id: 'persona_travel_sound',
              viName: 'Âm thanh phố',
              enName: 'Street Sound',
              iconName: '3d:🎧',
              sortOrder: 2,
            ),
            PersonaTagSeed(
              id: 'persona_travel_road',
              viName: 'Trên đường',
              enName: 'On The Road',
              iconName: '3d:✈️',
              sortOrder: 3,
            ),
          ],
      };

  static const Set<String> allKnownSeedIds = {
    'journey_food',
    'journey_travel',
    'journey_workout',
    'journey_memory',
    'persona_soul_peace',
    'persona_soul_grateful',
    'persona_soul_quiet',
    'persona_soul_alive',
    'persona_baby_first',
    'persona_baby_voice',
    'persona_baby_daily',
    'persona_baby_letter',
    'persona_pet_silly',
    'persona_pet_nap',
    'persona_pet_yummy',
    'persona_pet_walk',
    'persona_travel_food',
    'persona_travel_scenic',
    'persona_travel_sound',
    'persona_travel_road',
  };
}
