import 'package:flutter/widgets.dart';

/// 应用文字和画布标签共用同一组 MiSans 字体。
/// App text and canvas labels use the same MiSans families.
const appFont = TextStyle(
  fontFamily: 'MiSans',
  fontFamilyFallback: ['MiSansLatin', 'MiSansTC'],
);
