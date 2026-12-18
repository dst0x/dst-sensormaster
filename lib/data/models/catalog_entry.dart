/// Satu entri katalog sensor hasil pendataan folder Drive Dani.
///
/// Entri katalog belum tentu punya register: profil siap baca ada di
/// `SensorProfile`. Entri non-sensor ditandai [sensor] `false`.
class CatalogEntry {
  /// Kategori: Cuaca, Kualitas Air, Level Air, Tanah, Gas/Udara, Flow, dll.
  final String category;

  /// Nama sensor/dokumen.
  final String name;

  /// Merek bila terdeteksi dari nama file.
  final String brand;

  /// Model bila terdeteksi dari nama file.
  final String model;

  /// Jenis dokumen: datasheet, manual, protokol, dll.
  final String docType;

  /// Antarmuka komunikasi bila diketahui, mis. RS485 Modbus.
  final String iface;

  /// Catatan pendataan, mis. versi yang dipakai.
  final String note;

  /// Nama file utama di Drive.
  final String fileName;

  /// `true` bila entri ini sensor, `false` untuk dokumen non-sensor.
  final bool sensor;

  /// Semua file terkait entri ini (duplikat digabung).
  final List<String> files;

  /// Buat entri katalog.
  const CatalogEntry({
    required this.category,
    required this.name,
    this.brand = '',
    this.model = '',
    this.docType = '',
    this.iface = '',
    this.note = '',
    this.fileName = '',
    this.sensor = true,
    this.files = const [],
  });

  /// Baca entri dari JSON aset katalog.
  factory CatalogEntry.fromJson(Map<String, dynamic> j) => CatalogEntry(
    category: j['category'] as String? ?? '',
    name: j['name'] as String? ?? '',
    brand: j['brand'] as String? ?? '',
    model: j['model'] as String? ?? '',
    docType: j['docType'] as String? ?? '',
    iface: j['interface'] as String? ?? '',
    note: j['note'] as String? ?? '',
    fileName: j['fileName'] as String? ?? '',
    sensor: j['sensor'] == true,
    files: (j['files'] as List? ?? []).map((e) => '$e').toList(),
  );
}
