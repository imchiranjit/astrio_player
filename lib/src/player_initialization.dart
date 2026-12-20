import 'package:flutter/widgets.dart';
import 'package:flutter_fullscreen/flutter_fullscreen.dart';
import 'package:media_kit/media_kit.dart';

bool _fullscreenAvailable = false;
Future<void>? _initialization;

/// Whether the optional native/window/browser fullscreen plugin initialized.
bool get fullscreenAvailable => _fullscreenAvailable;

/// Call once, before runApp. The media engine is mandatory; fullscreen is
/// optional and falls back to normal embedded playback if unsupported.
Future<void> initializeAstrioPlayer() {
  WidgetsFlutterBinding.ensureInitialized();
  return _initialization ??= _initialize();
}

Future<void> _initialize() async {
  MediaKit.ensureInitialized();
  try {
    await FullScreen.ensureInitialized();
    _fullscreenAvailable = true;
  } catch (error) {
    debugPrint('[AstrioPlayer] Fullscreen unavailable: ${error.runtimeType}');
  }
}
