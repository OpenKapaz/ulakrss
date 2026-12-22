/// Supported font family presets for the mobile article reader.
enum ReaderFontFamily {
  sans('Sans', null),
  serif('Serif', 'serif'),
  mono('Mono', 'monospace');

  const ReaderFontFamily(this.label, this.fontFamilyName);

  final String label;
  final String? fontFamilyName;

  static ReaderFontFamily fromName(Object? raw) {
    if (raw is String) {
      for (final value in ReaderFontFamily.values) {
        if (value.name == raw) return value;
      }
    }
    return ReaderFontFamily.sans;
  }
}

/// Persisted typography settings for the mobile article reader.
class ReaderTypography {
  const ReaderTypography({
    this.fontSize = defaultFontSize,
    this.lineHeight = defaultLineHeight,
    this.fontFamily = ReaderFontFamily.sans,
  });

  static const double defaultFontSize = 16.0;
  static const double minFontSize = 13.0;
  static const double maxFontSize = 24.0;

  static const double defaultLineHeight = 1.62;
  static const double minLineHeight = 1.25;
  static const double maxLineHeight = 2.0;

  final double fontSize;
  final double lineHeight;
  final ReaderFontFamily fontFamily;

  ReaderTypography copyWith({
    double? fontSize,
    double? lineHeight,
    ReaderFontFamily? fontFamily,
  }) {
    return ReaderTypography(
      fontSize: (fontSize ?? this.fontSize).clamp(minFontSize, maxFontSize),
      lineHeight: (lineHeight ?? this.lineHeight).clamp(
        minLineHeight,
        maxLineHeight,
      ),
      fontFamily: fontFamily ?? this.fontFamily,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'font_size': fontSize,
      'line_height': lineHeight,
      'font_family': fontFamily.name,
    };
  }

  factory ReaderTypography.fromJson(Map<String, dynamic> json) {
    final rawSize = (json['font_size'] as num?)?.toDouble() ?? defaultFontSize;
    final rawHeight =
        (json['line_height'] as num?)?.toDouble() ?? defaultLineHeight;
    return ReaderTypography(
      fontSize: rawSize.clamp(minFontSize, maxFontSize),
      lineHeight: rawHeight.clamp(minLineHeight, maxLineHeight),
      fontFamily: ReaderFontFamily.fromName(json['font_family']),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ReaderTypography &&
            other.fontSize == fontSize &&
            other.lineHeight == lineHeight &&
            other.fontFamily == fontFamily);
  }

  @override
  int get hashCode => Object.hash(fontSize, lineHeight, fontFamily);
}
