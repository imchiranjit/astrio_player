import 'package:astrio_player/src/services/hls_adaptation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HlsAdaptation adaptation;

  setUp(() => adaptation = HlsAdaptation([400000, 1000000, 2400000]));

  int? sample(
    int seconds, {
    int active = 2400000,
    double? buffer,
    bool buffering = false,
    bool eof = false,
  }) => adaptation.sample(
    activeBitrate: active,
    elapsed: Duration(seconds: seconds),
    bufferedSeconds: buffer,
    buffering: buffering,
    endOfStream: eof,
  );

  test('steps down when the low buffer keeps draining', () {
    expect(sample(2, buffer: 2.5), isNull);
    expect(sample(4, buffer: 1.7), isNull);
    expect(sample(6, buffer: 0.8), 1000000);
  });

  test('does not downgrade a stable live buffer or a finished download', () {
    expect(sample(2, buffer: 1), isNull);
    expect(sample(4, buffer: 1), isNull);
    expect(sample(6, buffer: 1), isNull);
    expect(sample(8, buffer: 0.5, buffering: true, eof: true), isNull);
    expect(sample(10, buffer: 0, buffering: true, eof: true), isNull);
  });

  test('uses repeated stalls even when buffer duration is unavailable', () {
    expect(sample(2, buffering: true), isNull);
    expect(sample(4, buffering: true), 1000000);
    adaptation.switched(const Duration(seconds: 4), success: true);
    expect(sample(6, active: 1000000, buffering: true), isNull);
    expect(sample(8, active: 1000000, buffering: true), isNull);
    expect(sample(10, active: 1000000, buffering: true), 400000);
  });

  test('waits for sustained recovery before probing the next quality', () {
    adaptation.switched(const Duration(seconds: 8), success: true);
    expect(sample(32, active: 400000, buffer: 14), isNull);
    expect(sample(34, active: 400000, buffer: 11), isNull);
    expect(sample(36, active: 400000, buffer: 13), isNull);
    expect(sample(38, active: 400000, buffer: 13), isNull);
    expect(sample(40, active: 400000, buffer: 13), 1000000);
  });

  test('backs off after a failed switch', () {
    adaptation.switched(const Duration(seconds: 4), success: false);
    expect(sample(6, buffering: true), isNull);
    expect(sample(8, buffering: true), isNull);
    expect(sample(34, buffering: true), 1000000);
  });
}
