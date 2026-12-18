import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/features/home/detected_sensor.dart';

void main() {
  DetectedSensor entry(int slave, String parity, int stop, {int errors = 0}) =>
      DetectedSensor(
        slaveId: slave,
        settings: SerialSettings(9600, parity, stop),
        frameErrors: errors,
      );

  test('satu slave+baud cukup satu entri, duplikat toleransi dibuang', () {
    final detected = <DetectedSensor>[];
    expect(mergeDetected(detected, entry(7, 'N', 1)), isTrue);
    for (final (parity, stop) in [
      ('E', 1),
      ('O', 1),
      ('N', 2),
      ('E', 2),
      ('O', 2),
    ]) {
      expect(
        mergeDetected(detected, entry(7, parity, stop, errors: 3)),
        isFalse,
      );
    }
    expect(detected, hasLength(1));
    expect(detected.single.settings.label, '9600 8N1');

    expect(mergeDetected(detected, entry(8, 'N', 1)), isTrue);
    expect(mergeDetected(detected, entry(8, 'N', 2, errors: 2)), isFalse);
    expect(detected, hasLength(2));
  });

  test('setting asli parity even stop 2 tidak dipaksa jadi 8N1', () {
    // Temuan awal 8N1 hasil toleransi membawa framing error;
    // verifikasi ketat menemukan 8E2 bersih, itu yang ditampilkan.
    final detected = [entry(7, 'N', 1, errors: 5)];
    expect(mergeDetected(detected, entry(7, 'E', 2)), isTrue);
    expect(detected.single.settings.label, '9600 8E2');
    // Duplikat 8N1 kotor sesudahnya tidak menggantikannya lagi.
    expect(mergeDetected(detected, entry(7, 'N', 1, errors: 5)), isFalse);
    expect(detected.single.settings.label, '9600 8E2');
  });
}
