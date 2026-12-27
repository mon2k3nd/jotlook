import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/journey_icons.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/tag_icon_widget.dart';

enum _VaultStyleFilter { all, emoji, vector }

/// Ultra-clean monochrome 500+ Icon Vault Picker — PURE ICONS ONLY (zero 3D orb circles).
class IconVaultPickerSheet extends StatefulWidget {
  const IconVaultPickerSheet({
    super.key,
    required this.initialIconKey,
    required this.isVi,
  });

  final String initialIconKey;
  final bool isVi;

  static Future<String?> show(
    BuildContext context, {
    required String initialIconKey,
    required bool isVi,
  }) {
    return showJotlookFrostedSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => IconVaultPickerSheet(
        initialIconKey: initialIconKey,
        isVi: isVi,
      ),
    );
  }

  @override
  State<IconVaultPickerSheet> createState() => _IconVaultPickerSheetState();
}

class _IconVaultPickerSheetState extends State<IconVaultPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  TagIconCategory? _category;
  _VaultStyleFilter _style = _VaultStyleFilter.all;
  late String _selectedKey;

  @override
  void initState() {
    super.initState();
    _selectedKey = widget.initialIconKey;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final items = JourneyIconCatalog.search(
      query: _query,
      category: _category,
      only3d: switch (_style) {
        _VaultStyleFilter.all => null,
        _VaultStyleFilter.emoji => true,
        _VaultStyleFilter.vector => false,
      },
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.84,
      minChildSize: 0.55,
      maxChildSize: 0.94,
      builder: (ctx, scrollController) => Column(
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: JotlookSheetHandle(bottomMargin: 12),
          ),

          // Quiet editorial header with framed active icon preview
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tokens.slotEmpty,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tokens.hairline, width: 0.7),
                  ),
                  child: TagIconGlyph(
                    iconName: _selectedKey,
                    size: 23,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isVi ? 'Kho Icon' : 'Icon Library',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Text(
                        '${items.length} / ${JourneyIconCatalog.all.length}',
                        style: jotlookNumericStyle(
                          color: tokens.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                JotlookTapScale(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(ctx).pop(_selectedKey);
                  },
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tokens.textPrimary,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      widget.isVi ? 'Chọn' : 'Done',
                      style: TextStyle(
                        color: tokens.background,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Live bilingual search bar matching Obsidian Darkroom surface language
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              style: TextStyle(color: tokens.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: tokens.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
                hintText: widget.isVi
                    ? 'Tìm trà sữa, phở, mèo, gym, biển...'
                    : 'Search coffee, food, cat, gym, travel...',
                hintStyle: TextStyle(color: tokens.textMuted, fontSize: 13.5),
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: 15,
                  color: tokens.textMuted,
                ),
                suffixIcon: _query.isNotEmpty
                    ? GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        child: Icon(
                          LucideIcons.x,
                          size: 15,
                          color: tokens.textMuted,
                        ),
                      )
                    : null,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: BorderSide(color: tokens.hairline, width: 0.75),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: BorderSide(
                    color: tokens.textPrimary.withValues(alpha: 0.45),
                    width: 0.9,
                  ),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: BorderSide(color: tokens.hairline, width: 0.75),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Liquid Sliding Style Switcher: All | Trending | Minimal Vector
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: JotlookSlidingSegment<_VaultStyleFilter>(
              value: _style,
              height: 36,
              borderRadius: 11,
              options: [
                (_VaultStyleFilter.all, widget.isVi ? 'Tất cả' : 'All'),
                (_VaultStyleFilter.emoji, 'Trending'),
                (
                  _VaultStyleFilter.vector,
                  widget.isVi ? 'Nét mảnh' : 'Stroke',
                ),
              ],
              onChanged: (st) => setState(() => _style = st),
            ),
          ),
          const SizedBox(height: 10),

          // 13 Category Tabs with animated editorial underline & edge dissolve
          SizedBox(
            height: 36,
            child: JotlookEdgeFade(
              leftFade: 0.04,
              rightFade: 0.08,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                children: [
                  _catTab(
                    tokens: tokens,
                    label: widget.isVi ? 'Mọi chủ đề' : 'All',
                    selected: _category == null,
                    onTap: () => setState(() => _category = null),
                  ),
                  for (final cat in TagIconCategory.values)
                    _catTab(
                      tokens: tokens,
                      label: cat.label(widget.isVi),
                      selected: _category == cat,
                      onTap: () => setState(
                        () => _category = _category == cat ? null : cat,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Divider(height: 1, thickness: 0.5, color: tokens.hairline),

          // Pure 6-column icon grid (ZERO 3D orb circles!)
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      widget.isVi ? 'Không tìm thấy icon.' : 'No icons found.',
                      style: TextStyle(color: tokens.textMuted, fontSize: 13.5),
                    ),
                  )
                : GridView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 6,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.0,
                    ),
                    itemCount: items.length,
                    itemBuilder: (_, idx) {
                      final spec = items[idx];
                      final isSel = spec.key == _selectedKey;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(ctx).pop(spec.key);
                        },
                        child: JotlookTapScale(
                          scaleDown: 0.88,
                          haptic: false,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedKey = spec.key);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            curve: kEditorialCurve,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSel
                                  ? tokens.slotEmpty
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: isSel
                                    ? tokens.textPrimary
                                    : Colors.transparent,
                                width: 1.15,
                              ),
                            ),
                            child: TagIconGlyph(
                              iconName: spec.key,
                              size: 24,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _catTab({
    required JotlookThemeTokens tokens,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? tokens.textPrimary : tokens.textMuted,
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: kEditorialCurve,
              width: selected ? 14 : 0,
              height: 1.8,
              decoration: BoxDecoration(
                color: tokens.textPrimary,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
