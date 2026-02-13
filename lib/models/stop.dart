class Stop {
  final String id;
  final String name;
  final double lat;
  final double lng;
  final String? code; // GTFS stop_code

  const Stop({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    this.code,
  });

  factory Stop.fromJson(Map<String, dynamic> json) {
    return Stop(
      id: json['stopId']?.toString() ?? json['id']?.toString() ?? '',
      name: json['name'] as String? ?? '',
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
      code: json['code'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'stopId': id,
        'name': name,
        'lat': lat,
        'lng': lng,
        'code': code,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Stop && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => name;
}
