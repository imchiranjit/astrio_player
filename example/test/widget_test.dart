import 'package:astrio_player_example/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('source editor validates empty stream URL', (tester) async {
    await tester.pumpWidget(const PlayerExampleApp());
    expect(find.text('Open player'), findsOneWidget);
    await tester.ensureVisible(find.text('Open player'));
    await tester.tap(find.text('Open player'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an HLS URL'), findsOneWidget);
  });
}
