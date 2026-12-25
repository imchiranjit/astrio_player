import 'dart:io';

bool get isTizenEnvironment =>
    Platform.environment.containsKey('TIZEN_API_VERSION');
