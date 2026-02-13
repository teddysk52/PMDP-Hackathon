/// Helper: format DateTime → "HH:mm"
String _fmtTime(DateTime dt) =>
    '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

// ─── ITransfer ────────────────────────────────────────────
/// Transfer connection at a stop.
class StopTransfer {
  final String jobId;
  final String lineNumber;
  final String direction;
  /// Maximální čas, do kdy může řidič čekat
  DateTime? waitUntil;
  final bool isGuaranteed;
  /// Kolik minut navíc má řidič povoleno čekat
  int maxWaitMinutes;

  StopTransfer({
    required this.jobId,
    required this.lineNumber,
    required this.direction,
    this.waitUntil,
    this.isGuaranteed = false,
    this.maxWaitMinutes = 0,
  });

  /// Prodloužit čekání o X minut (dispatch extension)
  void extendWait(int extraMinutes) {
    maxWaitMinutes += extraMinutes;
    if (waitUntil != null) {
      waitUntil = waitUntil!.add(Duration(minutes: extraMinutes));
    }
  }

  factory StopTransfer.fromJson(Map<String, dynamic> json) {
    return StopTransfer(
      jobId: json['jobId'] as String,
      lineNumber: json['lineNumber'] as String,
      direction: json['direction'] as String,
      waitUntil: json['waitUntil'] != null
          ? DateTime.parse(json['waitUntil'] as String)
          : null,
      isGuaranteed: json['isGuaranteed'] as bool? ?? false,
      maxWaitMinutes: json['maxWaitMinutes'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'jobId': jobId,
        'lineNumber': lineNumber,
        'direction': direction,
        'waitUntil': waitUntil?.toIso8601String(),
        'isGuaranteed': isGuaranteed,
        'maxWaitMinutes': maxWaitMinutes,
      };

  /// Formatted waitUntil time (HH:mm) or empty string
  String get waitUntilFormatted =>
      waitUntil != null ? _fmtTime(waitUntil!) : '';
}

// ─── IStop ────────────────────────────────────────────────
class TripStop {
  final String stopId;
  final String name;
  final DateTime? arrivalTime;
  final DateTime? departureTime;
  final bool isTerminus;
  final List<StopTransfer> transfers;
  final double? lat;
  final double? lng;

  const TripStop({
    required this.stopId,
    required this.name,
    this.arrivalTime,
    this.departureTime,
    this.isTerminus = false,
    this.transfers = const [],
    this.lat,
    this.lng,
  });

  factory TripStop.fromJson(Map<String, dynamic> json) {
    return TripStop(
      stopId: json['stopId'] as String,
      name: json['name'] as String,
      arrivalTime: json['arrivalTime'] != null
          ? DateTime.parse(json['arrivalTime'] as String)
          : null,
      departureTime: json['departureTime'] != null
          ? DateTime.parse(json['departureTime'] as String)
          : null,
      isTerminus: json['isTerminus'] as bool? ?? false,
      transfers: (json['transfers'] as List<dynamic>?)
              ?.map((e) => StopTransfer.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'stopId': stopId,
        'name': name,
        'arrivalTime': arrivalTime?.toIso8601String(),
        'departureTime': departureTime?.toIso8601String(),
        'isTerminus': isTerminus,
        'transfers': transfers.map((t) => t.toJson()).toList(),
        'lat': lat,
        'lng': lng,
      };

  /// Formatted arrival (HH:mm) or ""
  String get arrivalFormatted =>
      arrivalTime != null ? _fmtTime(arrivalTime!) : '';

  /// Formatted departure (HH:mm) or ""
  String get departureFormatted =>
      departureTime != null ? _fmtTime(departureTime!) : '';

  /// Display time: "HH:mm" or "HH:mm–HH:mm"
  String get timeDisplay {
    if (arrivalTime == null && departureTime == null) return '';
    if (arrivalTime == null) return departureFormatted;
    if (departureTime == null) return arrivalFormatted;
    return arrivalFormatted == departureFormatted
        ? arrivalFormatted
        : '$arrivalFormatted–$departureFormatted';
  }
}

// ─── ITimetableJob ────────────────────────────────────────
class Trip {
  final String jobId;
  final String lineNumber;
  final String? vehicleId;
  final List<TripStop> stops;

  const Trip({
    required this.jobId,
    required this.lineNumber,
    this.vehicleId,
    required this.stops,
  });

  factory Trip.fromJson(Map<String, dynamic> json) {
    return Trip(
      jobId: json['jobId'] as String,
      lineNumber: json['lineNumber'] as String,
      vehicleId: json['vehicleId'] as String?,
      stops: (json['stops'] as List<dynamic>)
          .map((e) => TripStop.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'jobId': jobId,
        'lineNumber': lineNumber,
        'vehicleId': vehicleId,
        'stops': stops.map((s) => s.toJson()).toList(),
      };

  // ── Convenience getters (derived from stops) ──────────

  /// Direction: "FirstStop → LastStop"
  String get direction => stops.isNotEmpty
      ? '${stops.first.name} → ${stops.last.name}'
      : '';

  /// Departure time of first stop (HH:mm)
  String get startTime =>
      stops.isNotEmpty ? stops.first.departureFormatted : '';

  /// Arrival time of last stop (HH:mm)
  String get endTime =>
      stops.isNotEmpty ? stops.last.arrivalFormatted : '';

  /// First stop name
  String get startStop => stops.isNotEmpty ? stops.first.name : '';

  /// Last stop name
  String get endStop => stops.isNotEmpty ? stops.last.name : '';

  /// Vehicle type inferred from Plzeň line numbering
  String get vehicleType {
    final n = int.tryParse(lineNumber) ?? 0;
    if (n >= 1 && n <= 9) return 'tram';
    if (n >= 10 && n <= 19) return 'trolleybus';
    return 'bus';
  }
}
