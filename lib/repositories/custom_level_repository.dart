/// Summary record for a locally saved custom chamber draft.
class CustomLevelDraft {
  const CustomLevelDraft({
    required this.id,
    required this.name,
    required this.updatedAtIso,
    required this.jsonString,
  });

  final String id;
  final String name;
  final String updatedAtIso;
  final String jsonString;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'updatedAtIso': updatedAtIso,
        'jsonString': jsonString,
      };

  factory CustomLevelDraft.fromJson(Map<String, dynamic> json) {
    return CustomLevelDraft(
      id: json['id']?.toString() ?? 'custom_level',
      name: json['name']?.toString() ?? 'Untitled Chamber',
      updatedAtIso: json['updatedAtIso']?.toString() ?? '',
      jsonString: json['jsonString']?.toString() ?? '{}',
    );
  }
}

/// Abstract repository for custom level drafts created in the Level Maker (MP-PM-06 ISP/DIP).
abstract class CustomLevelRepository {
  Future<List<CustomLevelDraft>> loadAll();
  Future<bool> save(CustomLevelDraft draft);
  Future<bool> delete(String id);
}
