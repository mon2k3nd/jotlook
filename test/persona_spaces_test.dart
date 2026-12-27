import 'package:flutter_test/flutter_test.dart';
import 'package:jotlook/core/utils/daily_prompts.dart';
import 'package:jotlook/core/utils/jotlook_persona.dart';

void main() {
  group('Jotlook Persona Spaces Engine', () {
    test('Baby persona calculates exact age stamps and milestone birthday Time-Locks', () {
      const baby = PersonaProfile(
        persona: JotlookPersona.baby,
        onboarded: true,
        subjectName: 'Bơ',
        anchorDateYmd: '2025-06-15',
      );

      // Under 30 days
      expect(
        baby.formatMilestoneForDate(DateTime(2025, 7, 3), isVi: true),
        '18 ngày tuổi',
      );
      expect(
        baby.formatMilestoneForDate(
          DateTime(2025, 7, 3),
          isVi: true,
          compact: true,
        ),
        '18N TUỔI',
      );

      // Under 12 months
      expect(
        baby.formatMilestoneForDate(DateTime(2026, 1, 19), isVi: true),
        '7 tháng 4 ngày',
      );
      expect(
        baby.formatMilestoneForDate(
          DateTime(2026, 1, 19),
          isVi: true,
          compact: true,
        ),
        '7 THÁNG',
      );

      // 1 year 6 months
      expect(
        baby.formatMilestoneForDate(DateTime(2026, 12, 22), isVi: true),
        '1 tuổi 6 tháng',
      );
      expect(
        baby.formatMilestoneForDate(
          DateTime(2026, 12, 22),
          isVi: true,
          compact: true,
        ),
        '1T 6TH',
      );

      // Milestone birthday Time-Locks from 2026-12-22: 3rd, 10th/6th, and 18th birthday!
      final presets = baby.timeLockPresets(DateTime(2026, 12, 22), isVi: true);
      expect(presets.length, 3);
      expect(presets.first.shortLabel, 'SN 3T');
      expect(presets.first.unlockDateLocal, DateTime(2028, 6, 15, 9, 0));
      expect(presets.last.shortLabel, 'SN 18T');
      expect(presets.last.unlockDateLocal, DateTime(2043, 6, 15, 9, 0));
    });

    test('Pet persona calculates days together and Gotcha Day anniversary lock', () {
      const pet = PersonaProfile(
        persona: JotlookPersona.pet,
        onboarded: true,
        subjectName: 'Miu',
        anchorDateYmd: '2026-01-01',
      );

      expect(
        pet.formatMilestoneForDate(DateTime(2026, 1, 10), isVi: true),
        'Ngày thứ 10 cùng Miu',
      );
      expect(
        pet.formatMilestoneForDate(
          DateTime(2026, 1, 10),
          isVi: true,
          compact: true,
        ),
        'NGÀY 10',
      );

      final presets = pet.timeLockPresets(DateTime(2026, 12, 22), isVi: true);
      expect(presets.length, 3);
      expect(presets[2].shortLabel, 'Kỷ niệm');
      expect(presets[2].unlockDateLocal, DateTime(2027, 1, 1, 9, 0));
    });

    test('Travel and Soul personas provide distinct tags, copy, and personalized prompts', () {
      const travel = PersonaProfile(
        persona: JotlookPersona.travel,
        onboarded: true,
        subjectName: 'Đà Lạt 2026',
        anchorDateYmd: '2026-12-20',
      );
      const soul = PersonaProfile(
        persona: JotlookPersona.soul,
        onboarded: true,
        subjectName: 'An',
      );

      expect(
        travel.formatMilestoneForDate(DateTime(2026, 12, 22), isVi: true),
        'Ngày 3 hành trình',
      );
      expect(soul.formatMilestoneForDate(DateTime(2026, 12, 22), isVi: true), isNull);

      for (final persona in JotlookPersona.values) {
        expect(persona.tagSeeds.length, 4);
        for (final seed in persona.tagSeeds) {
          expect(JotlookPersonaX.allKnownSeedIds.contains(seed.id), isTrue);
          expect(seed.viName, isNotEmpty);
          expect(seed.enName, isNotEmpty);
        }
      }

      // Baby prompt substitutes actual child name cleanly (no raw `{name}` token)
      const baby = PersonaProfile(
        persona: JotlookPersona.baby,
        subjectName: 'Bơ',
      );
      for (var i = 0; i < DailyWhisperPrompts.babyPrompts.length; i++) {
        final prompt = DailyWhisperPrompts.forPersona(
          DateTime(2026, 12, 22),
          profile: baby,
          isVi: true,
          shuffleOffset: i,
        );
        expect(prompt.contains('{name}'), isFalse);
        expect(prompt.contains('Bơ'), isTrue);
      }
    });
  });
}
