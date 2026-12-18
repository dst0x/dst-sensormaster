// Satu baris katalog dari folder Drive. Katalog dan profil siap baca
// itu beda: entri di sini belum tentu registernya sudah diekstrak.
class CatalogEntry {
  final String category;
  final String name;
  final String brand;
  final String model;
  final String docType;
  final String busInterface;
  final String note;
  final String fileName;
  final bool isSensor;

  // Teks pencarian dihitung sekali saat parsing, bukan tiap ketikan.
  final String searchText;

  // File lain untuk sensor yang sama, duplikatnya digabung ke sini.
  final List<String> files;

  const CatalogEntry({
    required this.category,
    required this.name,
    this.brand = '',
    this.model = '',
    this.docType = '',
    this.busInterface = '',
    this.note = '',
    this.fileName = '',
    this.isSensor = true,
    this.files = const [],
    this.searchText = '',
  });

  factory CatalogEntry.fromJson(Map<String, dynamic> json) => CatalogEntry(
    category: json['category'] as String? ?? '',
    name: json['name'] as String? ?? '',
    brand: json['brand'] as String? ?? '',
    model: json['model'] as String? ?? '',
    docType: json['docType'] as String? ?? '',
    busInterface: json['interface'] as String? ?? '',
    note: json['note'] as String? ?? '',
    fileName: json['fileName'] as String? ?? '',
    isSensor: json['sensor'] == true,
    files: (json['files'] as List? ?? []).map((file) => '$file').toList(),
    searchText:
        '${json['name'] ?? ''} ${json['brand'] ?? ''} '
                '${json['model'] ?? ''} ${json['fileName'] ?? ''}'
            .toLowerCase(),
  );
}
