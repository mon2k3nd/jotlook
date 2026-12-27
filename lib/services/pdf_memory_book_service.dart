import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/security/memory_access_policy.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/jotlook_jpeg_metadata.dart';
import '../core/utils/vietnamese_search.dart';
import '../data/models/moment.dart';
import 'media_storage_service.dart';

enum MemoryBookPaperSize { a4, a5 }

enum MemoryBookTheme {
  minimal,
  editorial,
  classicFilm,
  organic,
  family,
  travel,
  baby,
  pet,
}

enum MemoryBookOrientation { portrait, landscape }

/// Offline printable Memory Book PDF generator (Section 10).
///
/// Privacy & integrity guarantees:
/// - Filters every moment through [MemoryAccessPolicy.canExportPlaintextMedia]
///   so sealed Time Capsules, trashed items, or locked vaults NEVER appear.
/// - Applies [ShareRedactionOptions] so GPS/location/subject names are omitted
///   by default unless explicitly opted in.
/// - Explicitly discloses that PDF contains still frames only (no public links).
class PdfMemoryBookService {
  PdfMemoryBookService._();
  static final PdfMemoryBookService instance = PdfMemoryBookService._();

  /// Loads a Unicode/Vietnamese-capable TTF from common system paths if
  /// available, falling back cleanly to Helvetica + ASCII-safe fallback text
  /// so PDF export NEVER crashes on missing font glyphs on Android/Windows/CI.
  static pw.Font? _tryLoadUnicodeFont() {
    const candidates = [
      '/system/fonts/Roboto-Regular.ttf',
      '/system/fonts/NotoSans-Regular.ttf',
      'C:\\Windows\\Fonts\\arial.ttf',
      '/Library/Fonts/Arial Unicode.ttf',
    ];
    for (final pathStr in candidates) {
      try {
        final f = File(pathStr);
        if (f.existsSync()) {
          final bytes = f.readAsBytesSync();
          return pw.Font.ttf(bytes.buffer.asByteData());
        }
      } catch (_) {}
    }
    return null;
  }

  static String _safeText(String input, bool hasUnicodeFont) {
    if (hasUnicodeFont) return input;
    // Strip diacritics cleanly if Helvetica fallback is active so PDF never
    // renders broken boxes or throws missing-glyph encoding errors.
    final ascii = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      final code = ch.codeUnitAt(0);
      if (code >= 32 && code <= 126) {
        ascii.write(ch);
      } else {
        final norm = VietnameseSearch.normalize(ch);
        ascii.write(norm.isNotEmpty ? norm : ' ');
      }
    }
    return ascii.toString();
  }

  static String localizedThemeLabel(MemoryBookTheme theme, {required bool isVi}) {
    return switch (theme) {
      MemoryBookTheme.minimal => isVi ? 'Tối giản' : 'Minimal',
      MemoryBookTheme.editorial => isVi ? 'Tạp chí' : 'Editorial',
      MemoryBookTheme.classicFilm => isVi ? 'Phim cổ điển' : 'Classic Film',
      MemoryBookTheme.organic => isVi ? 'Hữu cơ' : 'Organic',
      MemoryBookTheme.family => isVi ? 'Gia đình' : 'Family',
      MemoryBookTheme.travel => isVi ? 'Du lịch' : 'Travel',
      MemoryBookTheme.baby => isVi ? 'Bé yêu' : 'Baby',
      MemoryBookTheme.pet => isVi ? 'Thú cưng' : 'Pet',
    };
  }

  Future<File> generateMemoryBookPdf({
    required String title,
    required String subtitle,
    required List<Moment> moments,
    required MemoryAccessContext accessContext,
    ShareRedactionOptions redaction = const ShareRedactionOptions(),
    MemoryBookPaperSize paperSize = MemoryBookPaperSize.a4,
    MemoryBookTheme theme = MemoryBookTheme.editorial,
    MemoryBookOrientation orientation = MemoryBookOrientation.portrait,
    bool isVi = true,
    String? customDocsPath,
    String? customOutputPath,
  }) async {
    // Strictly enforce central access policy & share redaction
    final allowed = moments
        .where((m) => MemoryAccessPolicy.canExportPlaintextMedia(m, accessContext))
        .map((m) => MemoryAccessPolicy.redactForShare(m, options: redaction))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final docsPath =
        customDocsPath ?? (await MediaStorageService.instance.getDocsDir()).path;
    final outPath = customOutputPath ??
        p.join(
          (await getTemporaryDirectory()).path,
          'jotlook_memory_book_${DateTime.now().millisecondsSinceEpoch}.pdf',
        );

    // Offload image reads, EXIF stripping, PDF layout & atomic write off UI thread!
    await Isolate.run(() async {
      final unicodeFont = _tryLoadUnicodeFont();
      final hasUnicode = unicodeFont != null;
      final baseStyle = pw.TextStyle(
        font: unicodeFont,
        fontSize: 10.5,
        color: PdfColor.fromHex('#101218'),
      );
      final mutedStyle = pw.TextStyle(
        font: unicodeFont,
        fontSize: 9,
        color: PdfColor.fromHex('#505764'),
      );
      final brandRed = switch (theme) {
        MemoryBookTheme.minimal => PdfColor.fromHex('#101218'),
        MemoryBookTheme.editorial => PdfColor.fromHex('#D61F17'),
        MemoryBookTheme.classicFilm => PdfColor.fromHex('#7C4A21'),
        MemoryBookTheme.organic => PdfColor.fromHex('#2E6F5E'),
        MemoryBookTheme.family => PdfColor.fromHex('#B45309'),
        MemoryBookTheme.travel => PdfColor.fromHex('#1D4ED8'),
        MemoryBookTheme.baby => PdfColor.fromHex('#C2416C'),
        MemoryBookTheme.pet => PdfColor.fromHex('#5B4B8A'),
      };
      final themeTitle = localizedThemeLabel(theme, isVi: isVi);
      final baseFmt = paperSize == MemoryBookPaperSize.a5
          ? PdfPageFormat.a5
          : PdfPageFormat.a4;
      final format = orientation == MemoryBookOrientation.landscape
          ? baseFmt.landscape
          : baseFmt;

      final months = allowed
          .map((m) => m.localDate.length >= 7 ? m.localDate.substring(0, 7) : m.localDate)
          .toSet()
          .toList()
        ..sort();

      final doc = pw.Document(
        title: _safeText(title, hasUnicode),
        author: 'Jotlook (Offline)',
      );

      // 1. Cover Page
      doc.addPage(
        pw.Page(
          pageFormat: format,
          margin: const pw.EdgeInsets.all(42),
          build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Row(
                children: [
                  pw.Container(
                    width: 10,
                    height: 10,
                    decoration: pw.BoxDecoration(
                      color: brandRed,
                      shape: pw.BoxShape.circle,
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Text(
                    _safeText(
                      isVi
                          ? 'SÁCH KÝ ỨC JOTLOOK · $themeTitle'
                          : 'JOTLOOK MEMORY BOOK · $themeTitle',
                      hasUnicode,
                    ),
                    style: pw.TextStyle(
                      font: unicodeFont,
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.4,
                      color: PdfColor.fromHex('#505764'),
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _safeText(title, hasUnicode),
                    style: pw.TextStyle(
                      font: unicodeFont,
                      fontSize: 28,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#08090D'),
                    ),
                  ),
                  pw.SizedBox(height: 10),
                  pw.Text(
                    _safeText(subtitle, hasUnicode),
                    style: pw.TextStyle(
                      font: unicodeFont,
                      fontSize: 13,
                      color: PdfColor.fromHex('#505764'),
                    ),
                  ),
                  pw.SizedBox(height: 18),
                  pw.Container(height: 1, width: 80, color: brandRed),
                  pw.SizedBox(height: 14),
                  pw.Text(
                    _safeText(
                      isVi
                          ? '${allowed.length} khoảnh khắc · ${allowed.map((m) => m.localDate).toSet().length} ngày'
                          : '${allowed.length} moments · ${allowed.map((m) => m.localDate).toSet().length} days',
                      hasUnicode,
                    ),
                    style: baseStyle,
                  ),
                ],
              ),
              pw.Text(
                _safeText(
                  isVi
                      ? 'Lưu ý: Sách PDF lưu trữ khung hình tĩnh từ ảnh và clip LIVE của bạn — xuất 100% ngoại tuyến, không chứa liên kết công khai.'
                      : 'Note: This PDF Memory Book preserves still frames from your photos & LIVE clips — exported 100% offline with zero public links.',
                  hasUnicode,
                ),
                style: mutedStyle,
              ),
            ],
          ),
        ),
      );

      // 2. Content Pages (auto-paginated MultiPage for long captions & print margins)
      final widgets = <pw.Widget>[];

      for (final m in allowed) {
        pw.MemoryImage? memImg;
        final imgFile = File(p.joinAll([docsPath, ...m.imagePath.split('/')]));
        if (imgFile.existsSync()) {
          try {
            var bytes = imgFile.readAsBytesSync();
            if (bytes.length > 32) {
              // Strip raw GPS/EXIF/JOTLOOK_META_V1 segments before embedding in PDF!
              bytes = JotlookJpegMetadataCodec.stripAllMetadata(bytes);
              memImg = pw.MemoryImage(bytes);
            }
          } catch (_) {}
        }

        final dateLine = <String>[
          if (redaction.includeDate) m.localDate,
          if (redaction.includeTime) formatTimeHm(m.createdDateTime),
          if (redaction.includeLocation && (m.locationLabel ?? '').isNotEmpty)
            m.locationLabel!,
        ].join(' · ');

        widgets.add(
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 20),
            padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(
              color: PdfColor.fromHex('#E2E5EA'),
              width: 0.75,
            ),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (memImg != null) ...[
                pw.ClipRRect(
                  horizontalRadius: 8,
                  verticalRadius: 8,
                  child: pw.Image(
                    memImg,
                    width: paperSize == MemoryBookPaperSize.a5 ? 110 : 148,
                    height: paperSize == MemoryBookPaperSize.a5 ? 110 : 148,
                    fit: pw.BoxFit.cover,
                  ),
                ),
                pw.SizedBox(width: 14),
              ],
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (dateLine.isNotEmpty)
                      pw.Text(
                        _safeText(dateLine, hasUnicode),
                        style: pw.TextStyle(
                          font: unicodeFont,
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: brandRed,
                        ),
                      ),
                    if (m.caption.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 6),
                      pw.Text(
                        _safeText(m.caption.trim(), hasUnicode),
                        style: baseStyle,
                      ),
                    ],
                    if (m.hasVideo || m.hasAudio) ...[
                      pw.SizedBox(height: 8),
                      pw.Text(
                        _safeText(
                          m.hasVideo
                              ? (isVi
                                  ? '[Khung hình tĩnh từ clip LIVE 3s]'
                                  : '[Still frame from 3s LIVE clip]')
                              : (isVi
                                  ? '[Kỷ niệm kèm âm thanh gốc trên thiết bị]'
                                  : '[Includes ambient sound on device]'),
                          hasUnicode,
                        ),
                        style: mutedStyle,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (widgets.isNotEmpty) {
      // Optional Table of Contents + Color Palette summary when >= 2 months
      if (months.length >= 2) {
        doc.addPage(
          pw.Page(
            pageFormat: format,
            margin: const pw.EdgeInsets.all(40),
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                  pw.Text(
                    _safeText(
                      isVi
                          ? 'MỤC LỤC THEO THÁNG ($themeTitle)'
                          : 'MONTHLY CHAPTERS ($themeTitle)',
                      hasUnicode,
                    ),
                  style: pw.TextStyle(
                    font: unicodeFont,
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                    color: brandRed,
                  ),
                ),
                pw.SizedBox(height: 14),
                for (final ym in months)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 6),
                    child: pw.Text(
                      _safeText(
                        '• $ym — ${allowed.where((m) => m.localDate.startsWith(ym)).length} ${isVi ? "khoảnh khắc" : "moments"}',
                        hasUnicode,
                      ),
                      style: baseStyle,
                    ),
                  ),
              ],
            ),
          ),
        );
      }

      doc.addPage(
        pw.MultiPage(
          pageFormat: format,
          margin: const pw.EdgeInsets.all(36),
          footer: (ctx) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              '${ctx.pageNumber} / ${ctx.pagesCount}',
              style: mutedStyle,
            ),
          ),
          build: (_) => widgets,
        ),
      );
    }

    // Closing Page
    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: const pw.EdgeInsets.all(42),
        build: (_) => pw.Center(
          child: pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Container(
                width: 12,
                height: 12,
                decoration: pw.BoxDecoration(
                  color: brandRed,
                  shape: pw.BoxShape.circle,
                ),
              ),
              pw.SizedBox(height: 14),
              pw.Text(
                _safeText(
                  isVi
                      ? 'Mỗi ký ức đều có một hình dáng riêng.'
                      : 'Every memory has its own shape.',
                  hasUnicode,
                ),
                style: baseStyle,
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                _safeText(
                  isVi
                      ? 'JOTLOOK · SÁCH KÝ ỨC NGOẠI TUYẾN'
                      : 'JOTLOOK · OFFLINE MEMORY BOOK',
                  hasUnicode,
                ),
                style: mutedStyle,
              ),
            ],
          ),
        ),
      ),
    );

      final pdfBytes = await doc.save();
      MediaStorageService.writeFileAtomicallySync(outPath, pdfBytes);
    });
    return File(outPath);
  }
}
