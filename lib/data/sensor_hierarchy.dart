import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Hierarki Kategori -> Tipe sensor -> Profil. Kategori dari data
// profil; tipe diturunkan dari nama profil dengan kata kunci,
// urutan aturan dari yang paling spesifik.
const categoryOrder = [
  'Cuaca',
  'Tanah',
  'Kualitas Air',
  'Level Air',
  'Gas/Udara',
  'Flow',
];

String sensorTypeOf(String name, String category) {
  final n = name.toLowerCase();
  bool has(List<String> keys) => keys.any(n.contains);
  if (has(['weather station', 'aws', 'compact weather'])) {
    return 'Weather station';
  }
  if (has(['rain', 'hujan', 'tipping'])) return 'Rain gauge';
  if (has(['wind', 'angin', 'anemometer'])) return 'Angin';
  if (has(['radiation', 'pyranometer', 'par', 'uv ', 'solar'])) {
    return 'Radiasi/PAR/UV';
  }
  if (has(['evapor'])) return 'Evaporasi';
  if (has(['soil', 'mec10', 'moisture tanah'])) return 'Soil moisture/EC';
  if (has(['npk'])) return 'NPK tanah';
  if (has(['inclinometer', 'inclin'])) return 'Inclinometer';
  if (has(['encoder', 'displacement', 'crack'])) {
    return 'Encoder/displacement';
  }
  if (has(['ph'])) return category.contains('Tanah') ? 'pH tanah' : 'pH';
  if (has(['orp'])) return 'ORP';
  if (has(['dissolved oxygen', ' do ', 'do sensor', 'do-'])) return 'DO';
  if (has(['turbidity', 'tss', 'kekeruhan'])) return 'Turbidity/TSS';
  if (has(['cod', 'bod'])) return 'COD/BOD';
  if (has(['chlorophyll', 'bga', 'algae'])) return 'Klorofil/BGA';
  if (has(['conductivity', 'ec/', 'salinity', 'tds'])) {
    return 'EC/Conductivity';
  }
  if (has(['radar'])) return 'Radar level';
  if (has(['ultrasonic', 'ultrasonik'])) return 'Ultrasonik';
  if (has(['submersible', 'pressure level', 'water level', 'awlr'])) {
    return 'Submersible/tekanan';
  }
  if (has(['flow', 'debit', 'weir'])) return 'Flowmeter';
  if (has(['co2', 'carbon'])) return 'CO2';
  if (has(['voc'])) return 'VOC';
  if (has(['pm2', 'pm10', 'dust', 'particulate'])) return 'PM/debu';
  if (has(['nh3', 'no2', 'h2s', 'gas'])) return 'Gas beracun';
  if (has(['temperature', 'humidity', 'suhu', 'kelembapan', 'thp'])) {
    return 'Suhu & kelembapan';
  }
  return 'Lainnya';
}

List<String> categoriesOf(List<SensorProfile> profiles) {
  final present = {for (final p in profiles) p.category};
  return [
    for (final c in categoryOrder)
      if (present.contains(c)) c,
    for (final c in present)
      if (!categoryOrder.contains(c)) c,
  ];
}

List<String> typesOf(List<SensorProfile> profiles, String category) {
  final types = {
    for (final p in profiles)
      if (p.category == category) sensorTypeOf(p.name, p.category),
  }.toList()..sort();
  return types;
}

List<SensorProfile> profilesIn(
  List<SensorProfile> profiles,
  String category,
  String type,
) => [
  for (final p in profiles)
    if (p.category == category && sensorTypeOf(p.name, p.category) == type) p,
];
