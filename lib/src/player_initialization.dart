import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_fullscreen/flutter_fullscreen.dart';
import 'package:media_kit/media_kit.dart';

import 'services/playback_backend.dart';

bool _fullscreenAvailable = false;
Future<void>? _initialization;

/// Whether the optional native/window/browser fullscreen plugin initialized.
bool get fullscreenAvailable => _fullscreenAvailable;

/// Call once, before runApp. Initializes `media_kit` on desktop/web and skips
/// it on native Android/iOS (which use `video_player`). Fullscreen is optional
/// and falls back to normal embedded playback if unsupported.
Future<void> initializeAstrioPlayer() {
  WidgetsFlutterBinding.ensureInitialized();
  return _initialization ??= _initialize();
}

Future<void> _initialize() async {
  if (!usesMobileVideoPlayer(isWeb: kIsWeb, platform: defaultTargetPlatform)) {
    MediaKit.ensureInitialized();
  }
  try {
    await FullScreen.ensureInitialized();
    _fullscreenAvailable = true;
  } catch (error) {
    debugPrint('[AstrioPlayer] Fullscreen unavailable: ${error.runtimeType}');
  }
}
