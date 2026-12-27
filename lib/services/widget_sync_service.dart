import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:home_widget/home_widget.dart';
import 'package:path/path.dart' as p;
import '../core/security/memory_access_policy.dart';
import '../core/theme/jotlook_theme.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/organic_blob.dart';
import '../data/models/moment.dart';
import '../data/repositories/moment_repository.dart';
import 'media_storage_service.dart';

class WidgetSyncService {
  WidgetSyncService._();
  static final WidgetSyncService instance = WidgetSyncService._();

  static const String _androidTodayProvider = 'JotlookTodayWidgetProvider';
  static const String _androidMonthProvider = 'JotlookMonthWidgetProvider';

  /// Extracts the real dominant color of each of the last 7 days ending on
  /// [today] (oldest -> newest), strictly applying [MemoryAccessPolicy] so
  /// sealed, trashed, or app-locked memories NEVER leak onto Home Widgets!
  static List<int?> extractLast7DayColors(
    List<Moment> allMoments,
    DateTime today, {
    bool isAppLocked = false,
  }) {
    if (isAppLocked) {
      return List<int?>.filled(7, null);
    }
    final ctx = MemoryAccessContext(
      isAppLocked: isAppLocked,
      nowUtc: today.toUtc(),
    );
    final visible =
        allMoments.where((m) => MemoryAccessPolicy.canShowColorInWidget(m, ctx)).toList();
    final grouped = MomentRepository.groupByLocalDate(visible);
    final result = <int?>[];
    for (var offset = 6; offset >= 0; offset--) {
      final d = DateTime(today.year, today.month, today.day)
          .subtract(Duration(days: offset));
      final ymd = formatLocalDate(d);
      final cover = MomentRepository.pickDayCover(grouped[ymd] ?? const []);
      result.add(cover == null ? null : (cover.dominantColor ?? 0xFF8A8882));
    }
    return result;
  }

  /// Returns `0` if a Time Capsule is ready to unseal right now, `1..7` if the
  /// nearest upcoming Time Capsule unlocks within 7 days, or `null` otherwise.
  /// Always returns `null` when [isAppLocked] is true and ignores deleted or
  /// non-committed moments so locked vaults NEVER leak capsule presence!
  static int? nearestUpcomingCapsuleDays(
    List<Moment> allMoments,
    DateTime now, {
    bool isAppLocked = false,
  }) {
    if (isAppLocked) return null;
    final nowUtcMs = now.toUtc().millisecondsSinceEpoch;
    int? bestDays;
    for (final m in allMoments) {
      if (m.isDeleted || m.storageState != 'committed') continue;
      final unlockMs = m.unlockAt;
      if (unlockMs == null) continue;
      if (unlockMs <= nowUtcMs) return 0;
      final remainingMs = unlockMs - nowUtcMs;
      final days = (remainingMs / Duration.millisecondsPerDay).ceil();
      if (days <= 7 && (bestDays == null || days < bestDays)) {
        bestDays = days;
      }
    }
    return bestDays;
  }

  /// Renders crisp offscreen PNG snapshots for Today (2x2) and Month (4x4)
  /// widgets matching Jotlook's Obsidian Darkroom / Light Paper style.
  ///
  /// Privacy guarantee (Section 05.3 & 12): When [isAppLocked] is true (PIN
  /// enabled) OR [allowWidgetPhotos] is false, renders a neutral privacy-safe
  /// card without copying any user photo into launcher widget cache!
  Future<void> syncWidgets({
    required List<Moment> allMoments,
    required JotlookThemeTokens tokens,
    bool isAppLocked = false,
    bool allowWidgetPhotos = false,
    bool isVi = true,
  }) async {
    try {
      await MediaStorageService.instance.ensureDirectories();
      final docs = await MediaStorageService.instance.getDocsDir();
      final todayPng = p.join(docs.path, 'widgets', 'jotlook_today_widget.png');
      final monthPng = p.join(docs.path, 'widgets', 'jotlook_month_widget.png');

      await _renderTodayWidgetPng(
        outPath: todayPng,
        allMoments: allMoments,
        tokens: tokens,
        isAppLocked: isAppLocked,
        allowWidgetPhotos: allowWidgetPhotos,
      );
      await _renderMonthWidgetPng(
        outPath: monthPng,
        allMoments: allMoments,
        tokens: tokens,
        isAppLocked: isAppLocked,
        allowWidgetPhotos: allowWidgetPhotos,
        isVi: isVi,
      );

      await HomeWidget.saveWidgetData<String>(
        'today_widget_image_path',
        todayPng,
      );
      await HomeWidget.saveWidgetData<String>(
        'month_widget_image_path',
        monthPng,
      );

      await HomeWidget.updateWidget(
        androidName: _androidTodayProvider,
        iOSName: 'JotlookTodayWidget',
      );
      await HomeWidget.updateWidget(
        androidName: _androidMonthProvider,
        iOSName: 'JotlookMonthWidget',
      );
    } catch (_) {
      // Never crash if widget is not pinned or platform channel unavailable.
    }
  }

  void _drawCardChrome(
    Canvas canvas,
    double size,
    double radius,
    JotlookThemeTokens tokens,
  ) {
    final bgColor = tokens.background;
    final cardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size, size),
      Radius.circular(radius),
    );
    canvas.drawRRect(cardRect, Paint()..color = bgColor);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(1.0, 1.0, size - 2.0, size - 2.0),
        Radius.circular(radius - 1.0),
      ),
      Paint()
        ..color = tokens.hairline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _drawDashedPath(Canvas canvas, Path path, Color color, double strokeWidth) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      const dashLen = 14.0;
      const gapLen = 11.0;
      var dist = 0.0;
      while (dist < metric.length) {
        final end = math.min(dist + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist += dashLen + gapLen;
      }
    }
  }

  Future<void> _renderTodayWidgetPng({
    required String outPath,
    required List<Moment> allMoments,
    required JotlookThemeTokens tokens,
    bool isAppLocked = false,
    bool allowWidgetPhotos = false,
  }) async {
    const size = 400.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));

    _drawCardChrome(canvas, size, 48.0, tokens);

    final now = DateTime.now();
    final todayStr = formatLocalDate(now);
    final ctx = MemoryAccessContext(
      isAppLocked: isAppLocked,
      nowUtc: now.toUtc(),
      allowWidgetPhotos: allowWidgetPhotos,
    );
    final visibleMoments = allMoments
        .where((m) => MemoryAccessPolicy.canShowPhotoInWidget(m, ctx))
        .toList();
    final todayMoments =
        visibleMoments.where((m) => m.localDate == todayStr).toList();
    final latest = MomentRepository.pickDayCover(todayMoments) ??
        (visibleMoments.isNotEmpty ? visibleMoments.first : null);

    const photoSize = size - 84.0;
    const left = (size - photoSize) / 2.0;
    const top = 22.0;
    var drewPhoto = false;

    if (latest != null) {
      final file =
          await MediaStorageService.instance.resolveFile(latest.thumbPath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        final img = frame.image;
        try {
          final blobPath = OrganicBlobPathGenerator.buildPath(
            const Size(photoSize, photoSize),
            latest.effectiveBlobSpec,
          ).shift(const Offset(left, top));

          canvas.drawPath(
            blobPath.shift(const Offset(0, 6)),
            Paint()
              ..color = tokens.isDark
                  ? Colors.black.withValues(alpha: 0.28)
                  : const Color(0xFF253849).withValues(alpha: 0.08),
          );

          canvas.save();
          canvas.clipPath(blobPath);
          canvas.drawImageRect(
            img,
            Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            const Rect.fromLTWH(left, top, photoSize, photoSize),
            Paint()..filterQuality = FilterQuality.high,
          );
          canvas.restore();

          canvas.drawPath(
            blobPath,
            Paint()
              ..color = (tokens.isDark ? Colors.white : Colors.black)
                  .withValues(alpha: 0.12)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
          drewPhoto = true;
        } finally {
          img.dispose();
          codec.dispose();
        }
      }
    }

    if (!drewPhoto) {
      // Intentional Soft Sky organic silhouette inviting 1-tap capture
      final emptyBlob = OrganicBlobPathGenerator.buildPath(
        const Size(photoSize * 0.78, photoSize * 0.78),
        OrganicBlobSpec.random(now.day * 71 + now.month * 17),
      ).shift(
        Offset(
          (size - photoSize * 0.78) / 2.0,
          top + photoSize * 0.11,
        ),
      );
      _drawDashedPath(
        canvas,
        emptyBlob,
        tokens.brandAccent.withValues(alpha: 0.45),
        2.4,
      );
      // Minimalist Soft Sky bubble shutter ring in center
      final center = Offset(size / 2.0, top + photoSize / 2.0);
      canvas.drawCircle(
        center,
        24.0,
        Paint()
          ..color = tokens.brandAccent.withValues(alpha: 0.60)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      canvas.drawCircle(
        center,
        9.0,
        Paint()..color = tokens.brandPrimary.withValues(alpha: 0.85),
      );
    }

    // Discreet Time Capsule anticipation pill in top-right ONLY when unlocked
    // and a sealed capsule is ready to unseal (`✦`) or unlocking within 7 days.
    final capsuleDays = nearestUpcomingCapsuleDays(
      allMoments,
      now,
      isAppLocked: isAppLocked,
    );
    if (capsuleDays != null) {
      final badgeText = capsuleDays == 0 ? '✦' : '${capsuleDays}d';
      final pillW = capsuleDays == 0 ? 34.0 : 50.0;
      const pillH = 28.0;
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(size - 24.0 - pillW, 20.0, pillW, pillH),
        const Radius.circular(14.0),
      );
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = (tokens.isDark ? tokens.surfaceElevated : tokens.surface)
              .withValues(alpha: 0.90),
      );
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = tokens.textPrimary.withValues(
            alpha: capsuleDays == 0 ? 0.45 : 0.22,
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      final badgePb = ui.ParagraphBuilder(
        ui.ParagraphStyle(
          textAlign: TextAlign.center,
          fontSize: capsuleDays == 0 ? 15 : 14,
          fontWeight: FontWeight.w600,
        ),
      )
        ..pushStyle(ui.TextStyle(color: tokens.textPrimary))
        ..addText(badgeText);
      final badgePara = badgePb.build()
        ..layout(ui.ParagraphConstraints(width: pillW));
      canvas.drawParagraph(
        badgePara,
        Offset(
          size - 24.0 - pillW,
          20.0 + (pillH - badgePara.height) / 2.0,
        ),
      );
    }

    final dayLabel = '${now.day}/${now.month}';

    final leftPb = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: TextAlign.left,
        fontSize: 21,
        fontWeight: FontWeight.w600,
      ),
    )
      ..pushStyle(ui.TextStyle(color: tokens.textPrimary))
      ..addText(dayLabel);
    final leftPara = leftPb.build()
      ..layout(const ui.ParagraphConstraints(width: 140));
    canvas.drawParagraph(leftPara, const Offset(30, size - 52));

    // Quiet 7-day real-color droplet strip (oldest -> today) — hidden when locked!
    final weekColors = extractLast7DayColors(
      allMoments,
      now,
      isAppLocked: isAppLocked,
    );
    const dotStep = 19.0;
    const rightEdgeX = size - 34.0;
    const stripY = size - 38.0;
    for (var i = 0; i < weekColors.length; i++) {
      final cx = rightEdgeX - (weekColors.length - 1 - i) * dotStep;
      final argb = weekColors[i];
      final isTodayDot = i == weekColors.length - 1;
      if (argb != null) {
        final col = Color(argb);
        canvas.drawCircle(
          Offset(cx, stripY),
          isTodayDot ? 8.2 : 6.8,
          Paint()..color = col.withValues(alpha: 0.24),
        );
        canvas.drawCircle(
          Offset(cx, stripY),
          isTodayDot ? 6.2 : 5.2,
          Paint()..color = col,
        );
        if (isTodayDot) {
          canvas.drawCircle(
            Offset(cx, stripY),
            6.8,
            Paint()
              ..color = tokens.brandAccent
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4,
          );
        }
      } else {
        canvas.drawCircle(
          Offset(cx, stripY),
          isTodayDot ? 4.2 : 3.0,
          Paint()
            ..color = tokens.textMuted.withValues(
              alpha: isTodayDot ? 0.55 : 0.28,
            )
            ..style = isTodayDot ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = 1.4,
        );
      }
    }

    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = await picture.toImage(size.toInt(), size.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null) {
        MediaStorageService.writeFileAtomicallySync(
          outPath,
          byteData.buffer.asUint8List(),
        );
      }
    } finally {
      image?.dispose();
      picture.dispose();
    }
  }

  Future<void> _renderMonthWidgetPng({
    required String outPath,
    required List<Moment> allMoments,
    required JotlookThemeTokens tokens,
    bool isAppLocked = false,
    bool allowWidgetPhotos = false,
    bool isVi = true,
  }) async {
    // 420x420 ARGB = 705 KB — stays comfortably under Android's 1 MB Binder
    // RemoteViews IPC limit (prevents TransactionTooLargeException)!
    const size = 420.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));

    _drawCardChrome(canvas, size, 36.0, tokens);

    final now = DateTime.now();
    final monthPrefix =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-';
    final ctx = MemoryAccessContext(
      isAppLocked: isAppLocked,
      nowUtc: now.toUtc(),
      allowWidgetPhotos: allowWidgetPhotos,
    );
    final monthCount = isAppLocked
        ? 0
        : allMoments
            .where((m) =>
                MemoryAccessPolicy.canViewContent(m, ctx) &&
                m.localDate.startsWith(monthPrefix))
            .length;

    // Header: Month/Year left + photo count right
    final titlePb = ui.ParagraphBuilder(
      ui.ParagraphStyle(fontSize: 18, fontWeight: FontWeight.w600),
    )
      ..pushStyle(ui.TextStyle(color: tokens.textPrimary))
      ..addText('${now.month.toString().padLeft(2, '0')} · ${now.year}');
    final titlePara = titlePb.build()
      ..layout(const ui.ParagraphConstraints(width: 220));
    canvas.drawParagraph(titlePara, const Offset(22, 18));

    if (monthCount > 0) {
      final countPb = ui.ParagraphBuilder(
        ui.ParagraphStyle(
          textAlign: TextAlign.right,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      )
        ..pushStyle(ui.TextStyle(color: tokens.textMuted))
        ..addText('$monthCount');
      final countPara = countPb.build()
        ..layout(const ui.ParagraphConstraints(width: 100));
      canvas.drawParagraph(countPara, const Offset(size - 122, 22));
    }

    const cols = 7;
    const cellGap = 6.0;
    const padX = 20.0;
    final cellSize = (size - padX * 2 - cellGap * (cols - 1)) / cols;

    // Localized weekday bar
    final wdLabels = isVi
        ? const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
        : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    const wdY = 50.0;
    for (var c = 0; c < cols; c++) {
      final wx = padX + c * (cellSize + cellGap);
      final wPb = ui.ParagraphBuilder(
        ui.ParagraphStyle(
          textAlign: TextAlign.center,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      )
        ..pushStyle(ui.TextStyle(color: tokens.textMuted.withValues(alpha: 0.7)))
        ..addText(wdLabels[c]);
      final wPara = wPb.build()
        ..layout(ui.ParagraphConstraints(width: cellSize));
      canvas.drawParagraph(wPara, Offset(wx, wdY));
    }

    // Hairline divider
    canvas.drawLine(
      const Offset(padX, 68.0),
      const Offset(size - padX, 68.0),
      Paint()
        ..color = tokens.hairline.withValues(alpha: 0.7)
        ..strokeWidth = 1.0,
    );

    final grouped = MomentRepository.groupByLocalDate(
      allMoments
          .where((m) => MemoryAccessPolicy.canShowPhotoInWidget(m, ctx))
          .toList(),
    );
    final totalDays = daysInMonth(now.year, now.month);
    final offset = firstWeekdayOffsetMon(now.year, now.month);
    const topY = 78.0;

    for (var day = 1; day <= totalDays; day++) {
      final index = offset + (day - 1);
      final row = index ~/ cols;
      final col = index % cols;
      final x = padX + col * (cellSize + cellGap);
      final y = topY + row * (cellSize + cellGap);
      if (y + cellSize > size - 12.0) break;
      final rect = Rect.fromLTWH(x, y, cellSize, cellSize);
      final isToday = day == now.day;

      final ymd = formatLocalDate(DateTime(now.year, now.month, day));
      final cover = MomentRepository.pickDayCover(grouped[ymd] ?? const []);
      if (cover != null) {
        final f = await MediaStorageService.instance.resolveFile(cover.thumbPath);
        if (await f.exists()) {
          final bytes = await f.readAsBytes();
          final codec = await ui.instantiateImageCodec(bytes);
          final frame = await codec.getNextFrame();
          try {
            final cellBlob = OrganicBlobPathGenerator.buildPath(
              Size(cellSize, cellSize),
              cover.effectiveBlobSpec,
            ).shift(Offset(x, y));

            canvas.drawPath(
              cellBlob.shift(const Offset(0, 1.5)),
              Paint()
                ..color = tokens.isDark
                    ? Colors.black.withValues(alpha: 0.24)
                    : const Color(0xFF253849).withValues(alpha: 0.08),
            );
            canvas.save();
            canvas.clipPath(cellBlob);
            canvas.drawImageRect(
              frame.image,
              Rect.fromLTWH(
                0,
                0,
                frame.image.width.toDouble(),
                frame.image.height.toDouble(),
              ),
              rect,
              Paint()..filterQuality = FilterQuality.medium,
            );
            canvas.restore();
            canvas.drawPath(
              cellBlob,
              Paint()
                ..color = isToday
                    ? tokens.brandAccent
                    : tokens.bubbleSky
                        .withValues(alpha: tokens.isDark ? 0.42 : 0.62)
                ..style = PaintingStyle.stroke
                ..strokeWidth = isToday ? 2.0 : 1.1,
            );
          } finally {
            frame.image.dispose();
            codec.dispose();
          }
          continue;
        }
      }

      // Airy empty day numeral — zero gray box soup!
      if (isToday) {
        canvas.drawCircle(
          rect.center,
          cellSize * 0.44,
          Paint()..color = tokens.selectedSurface,
        );
      }

      final isFuture = day > now.day;
      final dPb = ui.ParagraphBuilder(
        ui.ParagraphStyle(
          textAlign: TextAlign.center,
          fontSize: 14,
          fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
        ),
      )
        ..pushStyle(
          ui.TextStyle(
            color: isToday
                ? tokens.brandAccent
                : tokens.textMuted.withValues(alpha: isFuture ? 0.34 : 0.78),
          ),
        )
        ..addText('$day');
      final dPara = dPb.build()
        ..layout(ui.ParagraphConstraints(width: cellSize));
      canvas.drawParagraph(
        dPara,
        Offset(x, y + (cellSize - dPara.height) / 2.0),
      );
    }

    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = await picture.toImage(size.toInt(), size.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null) {
        MediaStorageService.writeFileAtomicallySync(
          outPath,
          byteData.buffer.asUint8List(),
        );
      }
    } finally {
      image?.dispose();
      picture.dispose();
    }
  }
}
