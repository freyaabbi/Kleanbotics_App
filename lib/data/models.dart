// Plain data models mirroring the SQLite tables in AppDatabase.
//
// Each model has a `toMap` for writing and a `fromMap` factory for reading,
// using column names that match the schema exactly.

class AppUser {
  const AppUser({
    this.id,
    this.phone,
    this.email,
    required this.createdAt,
    required this.lastLoginAt,
  });

  final int? id;
  final String? phone;
  final String? email;
  final int createdAt; // epoch ms
  final int lastLoginAt; // epoch ms

  Map<String, Object?> toMap() => {
    'id': id,
    'phone': phone,
    'email': email,
    'created_at': createdAt,
    'last_login_at': lastLoginAt,
  };

  factory AppUser.fromMap(Map<String, Object?> m) => AppUser(
    id: m['id'] as int?,
    phone: m['phone'] as String?,
    email: m['email'] as String?,
    createdAt: m['created_at'] as int? ?? 0,
    lastLoginAt: m['last_login_at'] as int? ?? 0,
  );
}

class ScannedRobot {
  const ScannedRobot({
    this.id,
    required this.badge,
    required this.name,
    required this.mac,
    required this.dbm,
    required this.lastSeenAt,
  });

  final int? id;
  final String badge;
  final String name;
  final String mac;
  final String dbm;
  final int lastSeenAt; // epoch ms

  Map<String, Object?> toMap() => {
    'id': id,
    'badge': badge,
    'name': name,
    'mac': mac,
    'dbm': dbm,
    'last_seen_at': lastSeenAt,
  };

  factory ScannedRobot.fromMap(Map<String, Object?> m) => ScannedRobot(
    id: m['id'] as int?,
    badge: m['badge'] as String? ?? '',
    name: m['name'] as String? ?? '',
    mac: m['mac'] as String? ?? '',
    dbm: m['dbm'] as String? ?? '',
    lastSeenAt: m['last_seen_at'] as int? ?? 0,
  );
}

class FarmSetup {
  const FarmSetup({
    this.id,
    required this.robotName,
    required this.location,
    required this.capacity,
    required this.capacityUnit,
    required this.totalPanels,
    required this.rowCount,
    required this.createdAt,
    this.panelsPerRow = const [],
  });

  final int? id;
  final String robotName;
  final String location;
  final double capacity;
  final String capacityUnit; // 'kW' | 'MW'
  final int totalPanels;
  final int rowCount;
  final int createdAt; // epoch ms

  /// Panel count for each row, ordered by row index. Loaded from `farm_rows`.
  final List<int> panelsPerRow;

  Map<String, Object?> toMap() => {
    'id': id,
    'robot_name': robotName,
    'location': location,
    'capacity': capacity,
    'capacity_unit': capacityUnit,
    'total_panels': totalPanels,
    'row_count': rowCount,
    'created_at': createdAt,
  };

  factory FarmSetup.fromMap(
    Map<String, Object?> m, {
    List<int> panelsPerRow = const [],
  }) => FarmSetup(
    id: m['id'] as int?,
    robotName: m['robot_name'] as String? ?? '',
    location: m['location'] as String? ?? '',
    capacity: (m['capacity'] as num?)?.toDouble() ?? 0,
    capacityUnit: m['capacity_unit'] as String? ?? 'kW',
    totalPanels: m['total_panels'] as int? ?? 0,
    rowCount: m['row_count'] as int? ?? 0,
    createdAt: m['created_at'] as int? ?? 0,
    panelsPerRow: panelsPerRow,
  );
}

class PerformanceSession {
  const PerformanceSession({
    this.id,
    required this.robotName,
    required this.energyKwh,
    required this.batteryHealth,
    required this.cleaningCycles,
    required this.panelsCleaned,
    required this.uptime,
    required this.runtimeHours,
    required this.waterUsed,
    required this.distanceKm,
    required this.obstaclesAvoided,
    required this.rainPauses,
    required this.edgeStops,
    required this.recordedAt,
  });

  final int? id;
  final String robotName;
  final double energyKwh;
  final int batteryHealth; // percent
  final int cleaningCycles;
  final int panelsCleaned;
  final double uptime; // percent
  final double runtimeHours;
  final double waterUsed; // litres
  final double distanceKm;
  final int obstaclesAvoided;
  final int rainPauses;
  final int edgeStops;
  final int recordedAt; // epoch ms

  Map<String, Object?> toMap() => {
    'id': id,
    'robot_name': robotName,
    'energy_kwh': energyKwh,
    'battery_health': batteryHealth,
    'cleaning_cycles': cleaningCycles,
    'panels_cleaned': panelsCleaned,
    'uptime': uptime,
    'runtime_hours': runtimeHours,
    'water_used': waterUsed,
    'distance_km': distanceKm,
    'obstacles_avoided': obstaclesAvoided,
    'rain_pauses': rainPauses,
    'edge_stops': edgeStops,
    'recorded_at': recordedAt,
  };

  factory PerformanceSession.fromMap(Map<String, Object?> m) =>
      PerformanceSession(
        id: m['id'] as int?,
        robotName: m['robot_name'] as String? ?? '',
        energyKwh: (m['energy_kwh'] as num?)?.toDouble() ?? 0,
        batteryHealth: m['battery_health'] as int? ?? 0,
        cleaningCycles: m['cleaning_cycles'] as int? ?? 0,
        panelsCleaned: m['panels_cleaned'] as int? ?? 0,
        uptime: (m['uptime'] as num?)?.toDouble() ?? 0,
        runtimeHours: (m['runtime_hours'] as num?)?.toDouble() ?? 0,
        waterUsed: (m['water_used'] as num?)?.toDouble() ?? 0,
        distanceKm: (m['distance_km'] as num?)?.toDouble() ?? 0,
        obstaclesAvoided: m['obstacles_avoided'] as int? ?? 0,
        rainPauses: m['rain_pauses'] as int? ?? 0,
        edgeStops: m['edge_stops'] as int? ?? 0,
        recordedAt: m['recorded_at'] as int? ?? 0,
      );
}