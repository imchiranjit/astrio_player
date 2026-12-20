import 'package:astrio_player/astrio_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'invalid source displays an error without opening a native player',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AstrioPlayer(
              streamSource: StreamSource(
                videoUri: Uri.parse('file:///not-an-hls-url'),
              ),
              config: const AstrioPlayerConfig(allowFullscreen: false),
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
    },
  );
}
