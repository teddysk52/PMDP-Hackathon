class DriverProfile {
  final String id;
  final String name;
  final String depot;
  final String vehicleType; // bus, tram, trolleybus

  const DriverProfile({
    required this.id,
    required this.name,
    required this.depot,
    required this.vehicleType,
  });

  factory DriverProfile.fromJson(Map<String, dynamic> json) {
    return DriverProfile(
      id: json['id'] as String,
      name: json['name'] as String,
      depot: json['depot'] as String,
      vehicleType: json['vehicleType'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'depot': depot,
        'vehicleType': vehicleType,
      };
}
