import 'package:flutter/foundation.dart';

/// Windows, macOS or Linux: the app runs full screen and once.
bool get isDesktop => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.macOS ||
  TargetPlatform.linux => true,
  _ => false,
};
