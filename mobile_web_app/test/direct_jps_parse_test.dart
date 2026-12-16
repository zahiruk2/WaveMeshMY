import 'package:flutter_test/flutter_test.dart';

import 'package:wavemesh_my/models/models.dart';
import 'package:wavemesh_my/services/direct_jps_service.dart';

const dataThHtml = '''
<html><body><table>
<thead><tr><th>Station</th><th>Details</th></tr></thead>
<tbody>
<tr>
  <td data-th="Station ID">S001</td>
  <td data-th="Station Name">Sg Johor @ Rantau Panjang</td>
  <td data-th="District">Kota Tinggi</td>
  <td data-th="State">Johor</td>
  <td data-th="Main Basin (mm)">Sungai Johor</td>
  <td data-th="Sub River Basin (mm)">Sungai Johor</td>
  <td data-th="Last Update">08/12/2026 23:00</td>
  <td data-th="wl">2.45</td>
  <td data-th="Normal">0.50</td>
  <td data-th="Alert">1.80</td>
  <td data-th="Warning">2.30</td>
  <td data-th="Danger">2.70</td>
</tr>
<tr>
  <td data-th="Station ID">S002</td>
  <td data-th="Station Name">Sg Skudai @ Skudai</td>
  <td data-th="District">Johor Bahru</td>
  <td data-th="State">Johor</td>
  <td data-th="Main Basin (mm)">Sungai Skudai</td>
  <td data-th="Last Update">08/12/2026 22:30</td>
  <td data-th="wl">1.02</td>
  <td data-th="Normal">0.40</td>
  <td data-th="Alert">1.50</td>
  <td data-th="Warning">2.00</td>
  <td data-th="Danger">2.40</td>
</tr>
</tbody></table></body></html>
''';

const theadHtml = '''
<html><body><table>
<thead>
<tr><th rowspan="1">Station Name</th><th>State</th><th>District</th>
    <th>Water Level (m)</th><th>Alert</th><th>Warning</th><th>Danger</th>
    <th>Last Update</th></tr>
</thead>
<tbody>
<tr>
  <td>Sg Pahang @ Temerloh</td><td>Pahang</td><td>Temerloh</td>
  <td>3.10</td><td>2.50</td><td>3.00</td><td>3.80</td>
  <td>08/12/2026 21:15</td>
</tr>
</tbody></table></body></html>
''';

void main() {
  group('parseStationRows', () {
    test('parses data-th station rows with thresholds', () {
      final rows = parseStationRows(dataThHtml);
      expect(rows, hasLength(2));
      final first = rows.first;
      expect(first['station_id'], 'S001');
      expect(first['station_name'], 'Sg Johor @ Rantau Panjang');
      expect(first['level_m'], '2.45');
      expect(first['alert_m'], '1.80');
      expect(first['danger_m'], '2.70');
      expect(first['state'], 'Johor');
      expect(first['last_update'], '08/12/2026 23:00');
    });

    test('parses standard thead tables', () {
      final rows = parseStationRows(theadHtml);
      expect(rows, hasLength(1));
      expect(rows.first['station_name'], 'Sg Pahang @ Temerloh');
      expect(rows.first['level_m'], '3.10');
      expect(rows.first['warning_m'], '3.00');
    });

    test('returns nothing when the portal page has no station tables', () {
      expect(parseStationRows('<html><body>maintenance</body></html>'), isEmpty);
    });
  });

  group('stateCodeForPoint', () {
    test('maps map pins to Malaysian state codes', () {
      expect(stateCodeForPoint(1.5344, 103.6593), 'JHR');
      expect(stateCodeForPoint(3.1390, 101.6869), 'WLP');
      expect(stateCodeForPoint(2.9184, 101.6798), 'PTJ');
      expect(stateCodeForPoint(2.7297, 101.9384), 'NSN');
      expect(stateCodeForPoint(2.80, 101.80), 'NSN');
      expect(stateCodeForPoint(2.745, 101.71), 'SEL');
      expect(stateCodeForPoint(3.0730, 101.5180), 'SEL');
      expect(stateCodeForPoint(2.2846, 102.3210), 'MLK');
      expect(stateCodeForPoint(3.8166, 103.3260), 'PHG');
      expect(stateCodeForPoint(5.3290, 103.1370), 'TRG');
      expect(stateCodeForPoint(6.1180, 102.2380), 'KEL');
      expect(stateCodeForPoint(4.5975, 101.0901), 'PRK');
      expect(stateCodeForPoint(5.9800, 116.0720), 'SAB');
      expect(stateCodeForPoint(1.5600, 110.3450), 'SRK');
      expect(stateCodeForPoint(5.4140, 100.3290), 'PNG');
      expect(stateCodeForPoint(6.045, 100.35), 'KDH');
    });
  });

  group('floodWarningsFor', () {
    test('escalates per state and skips normal stations', () {
      final warnings = DirectJpsService.floodWarningsFor(const [
        JpsStation(
          stationCode: 'S001',
          stationName: 'Sg Johor @ Rantau Panjang',
          river: 'Sungai Johor',
          district: 'Kota Tinggi',
          state: 'Johor',
          currentLevelM: 2.45,
          status: 'warning',
        ),
        JpsStation(
          stationCode: 'S002',
          stationName: 'Sg Skudai @ Skudai',
          river: 'Sungai Skudai',
          district: 'Johor Bahru',
          state: 'Johor',
          currentLevelM: 1.02,
          status: 'normal',
        ),
        JpsStation(
          stationCode: 'S003',
          stationName: 'Sg Kelantan @ Guillemard',
          river: 'Sungai Kelantan',
          district: 'Pasir Mas',
          state: 'Kelantan',
          currentLevelM: 16.1,
          status: 'danger',
        ),
      ]);
      expect(warnings, hasLength(2));
      final johor =
          warnings.where((w) => w.state == 'Johor').single;
      expect(johor.status, 'warning');
      expect(johor.message, contains('2.45 m'));
      final kelantan =
          warnings.where((w) => w.state == 'Kelantan').single;
      expect(kelantan.status, 'danger');
    });

    test('keeps the strongest status per state', () {
      final warnings = DirectJpsService.floodWarningsFor(const [
        JpsStation(
          stationCode: 'A',
          stationName: 'A',
          river: 'Sungai A',
          state: 'Johor',
          currentLevelM: 2.0,
          status: 'watch',
        ),
        JpsStation(
          stationCode: 'B',
          stationName: 'B',
          river: 'Sungai B',
          state: 'Johor',
          currentLevelM: 3.0,
          status: 'danger',
        ),
      ]);
      expect(warnings, hasLength(1));
      expect(warnings.single.status, 'danger');
    });

    test('returns no warnings without stations', () {
      expect(DirectJpsService.floodWarningsFor(const []), isEmpty);
    });
  });
}
