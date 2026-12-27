import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../core/utils/journey_icons.dart';

enum JourneyExtraField {
  rating,
  cost,
  metric,
}

extension JourneyExtraFieldX on JourneyExtraField {
  static JourneyExtraField? fromKey(String key) {
    for (final item in JourneyExtraField.values) {
      if (item.name == key) return item;
    }
    return null;
  }
}

class Journey {
  const Journey({
    required this.id,
    required this.name,
    required this.colorHex,
    this.iconName = 'sparkles',
    this.enableGhostOverlay = false,
    this.extraFields = const [],
    this.sortOrder = 0,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String colorHex;
  final String iconName;
  final bool enableGhostOverlay;
  final List<JourneyExtraField> extraFields;
  final int sortOrder;
  final int createdAt;

  IconData get iconData => JourneyIconCatalog.iconFor(iconName);

  Color get color {
    final cleaned = colorHex.replaceFirst('#', '');
    final value = int.tryParse(
          cleaned.length == 6 ? 'FF$cleaned' : cleaned,
          radix: 16,
        ) ??
        0xFF8A8882;
    return Color(value);
  }

  bool get hasRating => extraFields.contains(JourneyExtraField.rating);
  bool get hasCost => extraFields.contains(JourneyExtraField.cost);
  bool get hasMetric => extraFields.contains(JourneyExtraField.metric);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'color_hex': colorHex,
      'icon_name': iconName,
      'enable_ghost_overlay': enableGhostOverlay ? 1 : 0,
      'extra_fields': jsonEncode(extraFields.map((e) => e.name).toList()),
      'sort_order': sortOrder,
      'created_at': createdAt,
    };
  }

  factory Journey.fromMap(Map<String, dynamic> map) {
    final rawFields = map['extra_fields'] as String? ?? '[]';
    final decoded = (jsonDecode(rawFields) as List<dynamic>?) ?? const [];
    final fields = decoded
        .map((e) => JourneyExtraFieldX.fromKey(e.toString()))
        .whereType<JourneyExtraField>()
        .toList();

    return Journey(
      id: map['id'] as String,
      name: map['name'] as String,
      colorHex: (map['color_hex'] as String?) ?? '#8A8882',
      iconName: (map['icon_name'] as String?) ?? 'sparkles',
      enableGhostOverlay:
          ((map['enable_ghost_overlay'] as num?)?.toInt() ?? 0) == 1,
      extraFields: fields,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
    );
  }

  Journey copyWith({
    String? id,
    String? name,
    String? colorHex,
    String? iconName,
    bool? enableGhostOverlay,
    List<JourneyExtraField>? extraFields,
    int? sortOrder,
    int? createdAt,
  }) {
    return Journey(
      id: id ?? this.id,
      name: name ?? this.name,
      colorHex: colorHex ?? this.colorHex,
      iconName: iconName ?? this.iconName,
      enableGhostOverlay: enableGhostOverlay ?? this.enableGhostOverlay,
      extraFields: extraFields ?? this.extraFields,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
