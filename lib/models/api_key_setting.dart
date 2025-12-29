class ApiKeySetting {
  final String id;
  final String name;
  final String key;
  final bool isSelected;

  ApiKeySetting({
    required this.id,
    required this.name,
    required this.key,
    this.isSelected = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'key': key,
      'isSelected': isSelected,
    };
  }

  factory ApiKeySetting.fromJson(Map<String, dynamic> json) {
    return ApiKeySetting(
      id: json['id'],
      name: json['name'],
      key: json['key'],
      isSelected: json['isSelected'] ?? false,
    );
  }

  ApiKeySetting copyWith({bool? isSelected}) {
    return ApiKeySetting(
      id: id,
      name: name,
      key: key,
      isSelected: isSelected ?? this.isSelected,
    );
  }
}
