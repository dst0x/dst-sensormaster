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

// Kelompok seri untuk dropdown profil: awalan huruf nama tampilan
// (RK110-01 -> Seri RK, CWT-SWD-A -> Seri CWT, Desun pH -> Seri
// Desun). Seri yang anggotanya sedikit masuk Lainnya supaya daftar
// tidak penuh judul kelompok berisi satu profil.
String profileSeriesOf(String displayName) {
  final prefix =
      RegExp(r'^[A-Za-z]+').firstMatch(displayName.trim())?.group(0) ?? '';
  if (prefix.length < 2) return 'Lainnya';
  // Kode pendek tetap kapital (RK, BGT, MCC), nama merek ditulis
  // biasa (Desun, Infwin).
  final label = prefix.length > 4
      ? '${prefix[0].toUpperCase()}${prefix.substring(1).toLowerCase()}'
      : prefix.toUpperCase();
  return 'Seri $label';
}

class ProfileSeriesGroup {
  final String title;
  final List<SensorProfile> profiles;
  const ProfileSeriesGroup(this.title, this.profiles);
}

// Urutan kelompok: seri terbanyak dulu, Lainnya selalu terakhir.
// Di dalam kelompok urut nama tampilan, lalu kategori dan nama
// penuh supaya profil bernama sama tetap bisa dibedakan.
List<ProfileSeriesGroup> groupProfilesBySeries(List<SensorProfile> profiles) {
  final bySeries = <String, List<SensorProfile>>{};
  for (final profile in profiles) {
    bySeries.putIfAbsent(profileSeriesOf(profile.displayName), () => []);
    bySeries[profileSeriesOf(profile.displayName)]!.add(profile);
  }
  final lainnya = <SensorProfile>[...?bySeries.remove('Lainnya')];
  final groups = <ProfileSeriesGroup>[];
  for (final entry in bySeries.entries) {
    if (entry.value.length < 3) {
      lainnya.addAll(entry.value);
    } else {
      groups.add(ProfileSeriesGroup(entry.key, entry.value));
    }
  }
  int byName(SensorProfile a, SensorProfile b) {
    final name = a.displayName.toLowerCase().compareTo(
      b.displayName.toLowerCase(),
    );
    if (name != 0) return name;
    final category = a.category.compareTo(b.category);
    if (category != 0) return category;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  for (final group in groups) {
    group.profiles.sort(byName);
  }
  groups.sort((a, b) {
    final count = b.profiles.length.compareTo(a.profiles.length);
    return count != 0 ? count : a.title.compareTo(b.title);
  });
  if (lainnya.isNotEmpty) {
    lainnya.sort(byName);
    groups.add(ProfileSeriesGroup('Lainnya', lainnya));
  }
  return groups;
}

// Kata kunci dicocokkan ke nama tampilan, nama penuh, kategori,
// tipe, dan SKU: ketik "rk110", "soil", atau "ph" sama-sama jalan.
bool profileMatchesQuery(SensorProfile profile, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final haystack =
      '${profile.displayName} ${profile.name} ${profile.category} '
              '${sensorTypeOf(profile.name, profile.category)} ${profile.sku}'
          .toLowerCase();
  return q.split(RegExp(r'\s+')).every(haystack.contains);
}
