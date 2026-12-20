import 'package:astrio_player/astrio_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'invalid source displays an error without opening a native player',
    (tester) async {
      const size = Size(320, 240);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(2),
              ),
              child: AstrioPlayer(
                streamSource: StreamSource(
                  videoUri: Uri.parse('file:///not-an-hls-url'),
                ),
                config: const AstrioPlayerConfig(
                  allowFullscreen: false,
                  showUrlSettings: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Playback unavailable'), findsOneWidget);
      expect(
        find.text('Enter a valid HTTP(S) HLS stream URL.'),
        findsOneWidget,
      );
      final changeUrl = find.widgetWithText(FilledButton, 'Change URL');
      await tester.ensureVisible(changeUrl);
      await tester.tap(changeUrl);
      await tester.pumpAndSettle();
      expect(find.text('Open stream'), findsOneWidget);
    },
  );
}
