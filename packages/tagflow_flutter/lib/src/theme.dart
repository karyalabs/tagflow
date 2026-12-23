import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show Block, CalloutTone, HeadingBlock;
import 'package:tagflow_flutter/src/code_theme.dart';
import 'package:tagflow_flutter/src/palette.dart';
import 'package:tagflow_flutter/src/scope.dart';

/// The typed design tokens a `TagflowView` renders with.
///
/// Make one with [TagflowTheme.from] and pass it to a view, or put it above
/// many views with a `TagflowScope`. Without either, a view uses
/// [TagflowTheme.of]. tagflow_flutter depends on no design system: an app
/// maps its own tokens (Material, Cupertino or its own) onto this class.
@immutable
class TagflowTheme {
  /// Creates a theme from explicit tokens.
  ///
  /// [headingStyles] holds six styles, one per heading level from 1 to 6.
  /// [calloutColors] holds a color for every [CalloutTone].
  const TagflowTheme({
    required this.paragraphStyle,
    required this.headingStyles,
    required this.inlineCodeStyle,
    required this.codeBlockStyle,
    required this.codeBlockBackground,
    required this.quoteBorder,
    required this.calloutColors,
    required this.linkStyle,
    required this.mutedStyle,
    required this.tableBorder,
    required this.dividerColor,
    this.blockSpacing = 12,
    this.headingSpacing = 24,
    this.listIndent = 24,
    this.codeTheme = TagflowCodeTheme.light,
  }) : assert(headingStyles.length == 6, 'one heading style per level');

  /// Creates a theme from a few typographic choices.
  ///
  /// Every token is derived from them, so a reading view needs only what
  /// makes it its own:
  ///
  /// ```dart
  /// TagflowTheme.from(
  ///   body: const TextStyle(fontFamily: 'Literata', fontSize: 18),
  ///   heading: const TextStyle(fontFamily: 'Inter', letterSpacing: -0.4),
  ///   palette: TagflowPalette.dark,
  /// )
  /// ```
  ///
  /// [body] styles paragraphs, and everything else starts from it. Its
  /// color comes from [palette] unless it sets one. [heading] is merged
  /// onto [body] for all six heading levels, whose sizes are the body size
  /// times [headingScale]. [code] is merged onto the monospace style of
  /// inline code and code blocks. Spacing follows the body size, so the
  /// rhythm holds at any size. Use [copyWith] to adjust single tokens.
  factory TagflowTheme.from({
    TagflowPalette palette = TagflowPalette.light,
    TextStyle body = const TextStyle(),
    TextStyle heading = const TextStyle(),
    TextStyle code = const TextStyle(),
    List<double> headingScale = const [1.75, 1.5, 1.25, 1.125, 1, 0.875],
  }) {
    assert(headingScale.length == 6, 'one scale per heading level');
    final size = body.fontSize ?? 16;
    final text = body.copyWith(
      color: body.color ?? palette.ink,
      fontSize: size,
      height: body.height ?? 1.5,
    );
    final mono = const TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
    ).merge(code);
    final accent = palette.accent;
    return TagflowTheme(
      paragraphStyle: text,
      headingStyles: [
        for (final scale in headingScale)
          text
              .copyWith(height: 1.25, fontWeight: FontWeight.w600)
              .merge(heading)
              .copyWith(fontSize: size * scale),
      ],
      inlineCodeStyle: mono.copyWith(
        fontSize: code.fontSize ?? size * 0.9,
        backgroundColor: code.backgroundColor ?? palette.wash,
      ),
      codeBlockStyle: mono.copyWith(
        fontSize: code.fontSize ?? size * 0.875,
        height: code.height ?? 1.4,
        color: code.color ?? palette.ink,
      ),
      codeBlockBackground: palette.wash,
      quoteBorder: BorderSide(color: palette.line, width: 4),
      calloutColors: palette.tones,
      linkStyle: TextStyle(
        color: accent,
        decoration: TextDecoration.underline,
        decorationColor: accent,
      ),
      mutedStyle: text.copyWith(fontSize: size * 0.75, color: palette.muted),
      tableBorder: BorderSide(color: palette.line),
      dividerColor: palette.line,
      blockSpacing: size * 0.75,
      headingSpacing: size * 1.5,
      listIndent: size * 1.5,
      codeTheme: palette.code,
    );
  }

  /// The theme for views below [context]: the one of the nearest
  /// `TagflowScope`, or one made from the ambient [DefaultTextStyle].
  ///
  /// The color of that style says whether the page is light or dark, so a
  /// view fits an app that sets its own brightness. Where it has none, the
  /// platform's brightness decides.
  factory TagflowTheme.of(BuildContext context) {
    final theme = TagflowSettings.of(context).theme;
    if (theme != null) return theme;
    final ambient = DefaultTextStyle.of(context).style;
    final isDark = switch (ambient.color) {
      final color? => color.computeLuminance() > 0.4,
      null => MediaQuery.maybePlatformBrightnessOf(context) == Brightness.dark,
    };
    final palette = isDark ? TagflowPalette.dark : TagflowPalette.light;
    return TagflowTheme.from(
      palette: palette.copyWith(ink: ambient.color),
      body: ambient,
    );
  }

  /// The style of paragraphs and the base style of other text.
  final TextStyle paragraphStyle;

  /// The styles of headings, indexed by level minus one.
  final List<TextStyle> headingStyles;

  /// The style merged onto spans with the code mark.
  ///
  /// Its font size is the one it has in a paragraph. In larger or smaller
  /// text, such as a heading, code grows or shrinks along.
  final TextStyle inlineCodeStyle;

  /// The style of code block text.
  final TextStyle codeBlockStyle;

  /// The background color of code blocks.
  final Color codeBlockBackground;

  /// The border on the leading edge of quotes.
  final BorderSide quoteBorder;

  /// The accent color of callouts, by tone.
  final Map<CalloutTone, Color> calloutColors;

  /// The style merged onto spans with a link.
  final TextStyle linkStyle;

  /// The style of secondary text, such as placeholders and image alt text.
  final TextStyle mutedStyle;

  /// The border around and between table cells.
  final BorderSide tableBorder;

  /// The color of dividers.
  final Color dividerColor;

  /// The vertical space between sibling blocks.
  final double blockSpacing;

  /// The vertical space above a heading that follows another block, which
  /// sets sections apart.
  final double headingSpacing;

  /// The horizontal space list items are indented by, which holds their
  /// bullet, number or checkbox.
  final double listIndent;

  /// The colors of highlighted code in code blocks.
  final TagflowCodeTheme codeTheme;

  /// The style of a heading of [level], from 1 to 6.
  TextStyle headingStyle(int level) => headingStyles[(level - 1).clamp(0, 5)];

  /// The accent color of a callout of [tone].
  Color calloutColor(CalloutTone tone) =>
      calloutColors[tone] ?? linkStyle.color ?? const Color(0xFF0969DA);

  /// The vertical space between [above] and the sibling [below] it.
  double spaceBetween(Block above, Block below) =>
      below is HeadingBlock ? headingSpacing : blockSpacing;

  /// The color that outlines what the keyboard is on.
  Color get focusColor =>
      linkStyle.color ?? paragraphStyle.color ?? const Color(0xFF0969DA);

  /// A copy with the given tokens replaced.
  TagflowTheme copyWith({
    TextStyle? paragraphStyle,
    List<TextStyle>? headingStyles,
    TextStyle? inlineCodeStyle,
    TextStyle? codeBlockStyle,
    Color? codeBlockBackground,
    BorderSide? quoteBorder,
    Map<CalloutTone, Color>? calloutColors,
    TextStyle? linkStyle,
    TextStyle? mutedStyle,
    BorderSide? tableBorder,
    Color? dividerColor,
    double? blockSpacing,
    double? headingSpacing,
    double? listIndent,
    TagflowCodeTheme? codeTheme,
  }) {
    return TagflowTheme(
      paragraphStyle: paragraphStyle ?? this.paragraphStyle,
      headingStyles: headingStyles ?? this.headingStyles,
      inlineCodeStyle: inlineCodeStyle ?? this.inlineCodeStyle,
      codeBlockStyle: codeBlockStyle ?? this.codeBlockStyle,
      codeBlockBackground: codeBlockBackground ?? this.codeBlockBackground,
      quoteBorder: quoteBorder ?? this.quoteBorder,
      calloutColors: calloutColors ?? this.calloutColors,
      linkStyle: linkStyle ?? this.linkStyle,
      mutedStyle: mutedStyle ?? this.mutedStyle,
      tableBorder: tableBorder ?? this.tableBorder,
      dividerColor: dividerColor ?? this.dividerColor,
      blockSpacing: blockSpacing ?? this.blockSpacing,
      headingSpacing: headingSpacing ?? this.headingSpacing,
      listIndent: listIndent ?? this.listIndent,
      codeTheme: codeTheme ?? this.codeTheme,
    );
  }

  /// The theme [t] of the way from this to [other], for animating
  /// between themes.
  TagflowTheme lerp(TagflowTheme? other, double t) {
    if (other == null) return this;
    TextStyle style(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t)!;
    return TagflowTheme(
      paragraphStyle: style(paragraphStyle, other.paragraphStyle),
      headingStyles: [
        for (var i = 0; i < 6; i++)
          style(headingStyles[i], other.headingStyles[i]),
      ],
      inlineCodeStyle: style(inlineCodeStyle, other.inlineCodeStyle),
      codeBlockStyle: style(codeBlockStyle, other.codeBlockStyle),
      codeBlockBackground: Color.lerp(
        codeBlockBackground,
        other.codeBlockBackground,
        t,
      )!,
      quoteBorder: BorderSide.lerp(quoteBorder, other.quoteBorder, t),
      calloutColors: {
        for (final tone in CalloutTone.values)
          tone: Color.lerp(calloutColor(tone), other.calloutColor(tone), t)!,
      },
      linkStyle: style(linkStyle, other.linkStyle),
      mutedStyle: style(mutedStyle, other.mutedStyle),
      tableBorder: BorderSide.lerp(tableBorder, other.tableBorder, t),
      dividerColor: Color.lerp(dividerColor, other.dividerColor, t)!,
      blockSpacing: lerpDouble(blockSpacing, other.blockSpacing, t)!,
      headingSpacing: lerpDouble(headingSpacing, other.headingSpacing, t)!,
      listIndent: lerpDouble(listIndent, other.listIndent, t)!,
      codeTheme: codeTheme.lerp(other.codeTheme, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TagflowTheme &&
          other.paragraphStyle == paragraphStyle &&
          listEquals(other.headingStyles, headingStyles) &&
          other.inlineCodeStyle == inlineCodeStyle &&
          other.codeBlockStyle == codeBlockStyle &&
          other.codeBlockBackground == codeBlockBackground &&
          other.quoteBorder == quoteBorder &&
          mapEquals(other.calloutColors, calloutColors) &&
          other.linkStyle == linkStyle &&
          other.mutedStyle == mutedStyle &&
          other.tableBorder == tableBorder &&
          other.dividerColor == dividerColor &&
          other.blockSpacing == blockSpacing &&
          other.headingSpacing == headingSpacing &&
          other.listIndent == listIndent &&
          other.codeTheme == codeTheme;

  @override
  int get hashCode => Object.hash(
    paragraphStyle,
    Object.hashAll(headingStyles),
    inlineCodeStyle,
    codeBlockStyle,
    codeBlockBackground,
    quoteBorder,
    linkStyle,
    mutedStyle,
    tableBorder,
    dividerColor,
    blockSpacing,
    headingSpacing,
    listIndent,
    codeTheme,
  );
}
