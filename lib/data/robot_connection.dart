import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

/// Lifecycle of the serial link to the robot, surfaced to the UI.
enum RobotLinkState { disconnected, connecting, connected }

/// A device as seen by a BLE scan or the bonded list. Plugin-agnostic so the UI
/// never has to import `flutter_blue_plus` types directly.
@immutable
class RobotDevice {
  const RobotDevice({
    required this.address,
    this.name,
    this.rssi = 0,
    this.bonded = false,
  });

  final String address; // BLE remote id (MAC on Android)
  final String? name;
  final int rssi; // 0 when unknown (e.g. a bonded device not seen this scan)
  final bool bonded;
}

/// A live snapshot of everything the robot reports over its BLE serial link.
///
/// Every field is nullable where the robot might not report it yet, so the UI
/// can show a placeholder until the first telemetry line arrives. Values are
/// parsed from the robot's own UART output — see [RobotConnection] for the
/// expected wire format.
@immutable
class RobotTelemetry {
  const RobotTelemetry({
    this.cleaning = false,
    this.currentRow,
    this.totalRows,
    this.batteryPercent,
    this.batteryHealth,
    this.speed,
    this.direction,
    this.rain = false,
    this.edgeDistanceM,
    this.obstacleDetected = false,
    this.obstacleFrontM,
    this.obstacleLeftM,
    this.obstacleRightM,
    this.obstacleRearM,
    this.updatedAt,
  });

  final bool cleaning; // the robot reports its motors are running
  final int? currentRow;
  final int? totalRows;
  final int? batteryPercent;
  final int? batteryHealth;
  final double? speed; // PWM/speed percentage (0–100), not m/s
  final String? direction; // FORWARD/BACKWARD/LEFT/RIGHT/STOPPED
  final bool rain;
  final double? edgeDistanceM;
  final bool obstacleDetected; // an obstacle is in the robot's path right now
  final double? obstacleFrontM;
  final double? obstacleLeftM;
  final double? obstacleRightM;
  final double? obstacleRearM;
  final DateTime? updatedAt;

  RobotTelemetry copyWith({
    bool? cleaning,
    int? currentRow,
    int? totalRows,
    int? batteryPercent,
    int? batteryHealth,
    double? speed,
    String? direction,
    bool? rain,
    double? edgeDistanceM,
    bool? obstacleDetected,
    double? obstacleFrontM,
    double? obstacleLeftM,
    double? obstacleRightM,
    double? obstacleRearM,
  }) {
    return RobotTelemetry(
      cleaning: cleaning ?? this.cleaning,
      currentRow: currentRow ?? this.currentRow,
      totalRows: totalRows ?? this.totalRows,
      batteryPercent: batteryPercent ?? this.batteryPercent,
      batteryHealth: batteryHealth ?? this.batteryHealth,
      speed: speed ?? this.speed,
      direction: direction ?? this.direction,
      rain: rain ?? this.rain,
      edgeDistanceM: edgeDistanceM ?? this.edgeDistanceM,
      obstacleDetected: obstacleDetected ?? this.obstacleDetected,
      obstacleFrontM: obstacleFrontM ?? this.obstacleFrontM,
      obstacleLeftM: obstacleLeftM ?? this.obstacleLeftM,
      obstacleRightM: obstacleRightM ?? this.obstacleRightM,
      obstacleRearM: obstacleRearM ?? this.obstacleRearM,
      updatedAt: DateTime.now(),
    );
  }
}

/// Single owner of the **BLE (GATT)** link to the robot.
///
/// The robot's module is labelled "HC-05" but is actually a BLE serial module
/// (HM-10 / AT-09 class) — it only speaks Bluetooth Low Energy, not Classic SPP.
/// We connect over GATT and pipe bytes through a single "serial" characteristic:
/// notifications are the robot's UART output (RX), writes are our commands (TX).
///
/// ## Wire format this service speaks (unchanged from the old SPP transport)
///
/// Commands sent to the robot (newline-terminated ASCII):
///   START / STOP         power the motors on / off
///   SPEED [percent]      e.g. "SPEED 60"  (0–100 PWM/speed %)
///   MODE ECO|NORMAL|MAX
///   DIR FORWARD|BACKWARD|LEFT|RIGHT|STOP
///   OBSTACLE ON|OFF      enable / disable obstacle detection
///
/// Telemetry read from the robot (one reading per line, '\n' terminated).
/// Either a JSON object, or `KEY:VALUE` tokens separated by `;`, `,` or space:
///   STATUS:cleaning;ROW:3/6;BAT:82;SPD:60;RAIN:0;EDGE:1.4;
///   FRONT:1.5;LEFT:1.2;RIGHT:0.9;REAR:2.0;OBST:1
/// Recognised keys: STATUS, ROW (`n/m` or ROW + ROWS/TOTAL), BAT/BATTERY,
/// HEALTH, SPD/SPEED (%), DIR, RAIN, EDGE, OBST/OBSTACLE (1 => obstacle
/// detected now), FRONT, LEFT, RIGHT, REAR.
/// Unknown keys are ignored, so the firmware can add fields freely.
class RobotConnection {
  RobotConnection._();
  static final RobotConnection instance = RobotConnection._();

  final ValueNotifier<RobotLinkState> linkState =
      ValueNotifier(RobotLinkState.disconnected);
  final ValueNotifier<RobotTelemetry> telemetry =
      ValueNotifier(const RobotTelemetry());

  BluetoothDevice? _device;
  BluetoothCharacteristic? _txChar; // we write commands here
  BluetoothCharacteristic? _rxChar; // we subscribe for telemetry here
  StreamSubscription<List<int>>? _inputSub;
  StreamSubscription<BluetoothConnectionState>? _connStateSub;
  final StringBuffer _lineBuffer = StringBuffer();

  String? connectedAddress;
  String? connectedName;

  /// The last connection failure reason, for surfacing to the UI. Null after a
  /// successful connect.
  String? lastError;

  bool get isConnected =>
      _device != null && linkState.value == RobotLinkState.connected;

  // ---- Adapter / permissions -----------------------------------------------

  /// Ensures permissions are granted and the Bluetooth radio is on. Prompts the
  /// user for both if needed.
  Future<bool> ensureReady() async {
    try {
      if (!await FlutterBluePlus.isSupported) return false;
    } catch (_) {
      return false;
    }
    if (!await _ensurePermissions()) return false;

    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      try {
        await FlutterBluePlus.turnOn(); // Android system prompt
      } catch (_) {}
      try {
        await FlutterBluePlus.adapterState
            .firstWhere((s) => s == BluetoothAdapterState.on)
            .timeout(const Duration(seconds: 12));
      } catch (_) {}
    }
    return FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on;
  }

  Future<bool> _ensurePermissions() async {
    // Android 12+ needs bluetoothScan + bluetoothConnect. On older Android these
    // report granted automatically and location is what gates BLE scanning.
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    final scan = statuses[Permission.bluetoothScan] ?? PermissionStatus.denied;
    final connect =
        statuses[Permission.bluetoothConnect] ?? PermissionStatus.denied;
    return scan.isGranted && connect.isGranted;
  }

  /// True when the adapter is currently on.
  bool get adapterIsOn =>
      FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on;

  /// Emits whether the adapter is on whenever it changes.
  Stream<bool> onAdapterStateChanged() =>
      FlutterBluePlus.adapterState.map((s) => s == BluetoothAdapterState.on);

  // ---- Discovery ------------------------------------------------------------

  /// Devices already bonded with this phone. Shown immediately so a previously
  /// paired robot appears before a fresh scan completes.
  Future<List<RobotDevice>> bondedDevices() async {
    try {
      final list = await FlutterBluePlus.bondedDevices;
      return [
        for (final d in list)
          RobotDevice(
            address: d.remoteId.str,
            name: d.platformName.isEmpty ? null : d.platformName,
            rssi: 0,
            bonded: true,
          ),
      ];
    } catch (e) {
      debugPrint('bondedDevices failed: $e');
      return [];
    }
  }

  /// Live BLE discovery of nearby devices. The returned stream emits each device
  /// as it is seen (with a fresh RSSI) and completes when the scan stops.
  Stream<RobotDevice> scan() {
    final controller = StreamController<RobotDevice>();
    StreamSubscription<List<ScanResult>>? resultsSub;
    StreamSubscription<bool>? scanningSub;

    controller.onListen = () async {
      resultsSub = FlutterBluePlus.onScanResults.listen(
        (results) {
          for (final r in results) {
            if (controller.isClosed) break;
            final name = r.device.platformName.isNotEmpty
                ? r.device.platformName
                : r.advertisementData.advName;
            controller.add(RobotDevice(
              address: r.device.remoteId.str,
              name: name.isEmpty ? null : name,
              rssi: r.rssi,
            ));
          }
        },
        onError: (Object e) {
          if (!controller.isClosed) controller.addError(e);
        },
      );

      // Close our stream once the radio actually stops scanning.
      scanningSub = FlutterBluePlus.isScanning.listen((scanning) {
        if (!scanning && !controller.isClosed) controller.close();
      });

      try {
        await FlutterBluePlus.startScan(
          timeout: const Duration(seconds: 15),
          androidUsesFineLocation: false,
        );
      } catch (e) {
        if (!controller.isClosed) {
          controller.addError(e);
          await controller.close();
        }
      }
    };

    controller.onCancel = () async {
      await resultsSub?.cancel();
      await scanningSub?.cancel();
      await stopScan();
    };

    return controller.stream;
  }

  Future<void> stopScan() async {
    try {
      if (FlutterBluePlus.isScanningNow) await FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  // ---- Connect / disconnect -------------------------------------------------

  /// Connects to [address] over BLE, discovers the serial characteristic and
  /// starts streaming telemetry. Returns true once the link is open.
  ///
  /// [pin] is accepted for API compatibility with the old SPP transport but is
  /// unused — BLE modules of this class bond without a classic PIN.
  Future<bool> connect(
    String address, {
    String? name,
    String pin = '1234',
  }) async {
    if (linkState.value == RobotLinkState.connecting) return false;
    linkState.value = RobotLinkState.connecting;
    lastError = null;
    try {
      // Drop anything left over from a previous attempt.
      await _teardown();
      await stopScan();

      final device = BluetoothDevice.fromId(address);
      _device = device;

      // Watch for drops. Ignore the initial `disconnected` events that arrive
      // while we're still in the connecting phase.
      _connStateSub = device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected &&
            linkState.value == RobotLinkState.connected) {
          _handleDropped();
        }
      });

      // `mtu: null` skips MTU negotiation, which some HM-10 clones choke on.
      await device.connect(
        timeout: const Duration(seconds: 20),
        mtu: null,
      );

      final services = await device.discoverServices();
      _selectCharacteristics(services);
      if (_rxChar == null || _txChar == null) {
        lastError = 'Connected, but this device has no serial characteristic. '
            'Ask the firmware engineer for the BLE service/characteristic UUIDs '
            '(e.g. FFE0/FFE1 for HM-10).';
        await _teardown();
        linkState.value = RobotLinkState.disconnected;
        return false;
      }

      await _rxChar!.setNotifyValue(true);
      _inputSub = _rxChar!.onValueReceived.listen(
        _onBytes,
        onError: (_) => _handleDropped(),
      );
      device.cancelWhenDisconnected(_inputSub!);

      connectedAddress = address;
      connectedName = name;
      _lineBuffer.clear();

      linkState.value = RobotLinkState.connected;
      return true;
    } catch (e) {
      debugPrint('RobotConnection.connect failed: $e');
      lastError = _friendlyError(e);
      await _teardown();
      linkState.value = RobotLinkState.disconnected;
      return false;
    }
  }

  /// Picks the characteristic used for the serial pipe. Preference order:
  ///   1. HM-10 / AT-09: `FFE1` (one characteristic does both notify + write).
  ///   2. Nordic UART: write `6E400002…`, notify `6E400003…`.
  ///   3. Fallback: first notify-capable char for RX, first writable one for TX.
  void _selectCharacteristics(List<BluetoothService> services) {
    _txChar = null;
    _rxChar = null;

    BluetoothCharacteristic? ffe1;
    BluetoothCharacteristic? nordicTx;
    BluetoothCharacteristic? nordicRx;
    BluetoothCharacteristic? anyNotify;
    BluetoothCharacteristic? anyWrite;

    for (final service in services) {
      for (final c in service.characteristics) {
        final uuid = c.uuid.toString().toLowerCase();
        final p = c.properties;
        if (uuid.contains('ffe1')) ffe1 = c;
        if (uuid.contains('6e400002')) nordicTx = c;
        if (uuid.contains('6e400003')) nordicRx = c;
        if (p.notify || p.indicate) anyNotify ??= c;
        if (p.write || p.writeWithoutResponse) anyWrite ??= c;
      }
    }

    if (ffe1 != null) {
      _rxChar = ffe1;
      _txChar = ffe1;
    } else if (nordicTx != null && nordicRx != null) {
      _rxChar = nordicRx;
      _txChar = nordicTx;
    } else {
      _rxChar = anyNotify;
      _txChar = anyWrite;
    }
  }

  /// Keeps the raw platform error visible on-device (no logcat needed).
  String _friendlyError(Object? e) {
    var msg = e?.toString() ?? 'Unknown error';
    final m = RegExp(r'message:\s*(.*?)(?:,\s*details:|$)', dotAll: true)
        .firstMatch(msg);
    if (m != null && m.group(1)!.trim().isNotEmpty) msg = m.group(1)!.trim();
    return 'Connect failed. $msg';
  }

  Future<void> disconnect() async {
    await _teardown();
    linkState.value = RobotLinkState.disconnected;
  }

  void _handleDropped() {
    // Remote closed the link (robot powered off / out of range).
    _teardown();
    linkState.value = RobotLinkState.disconnected;
  }

  Future<void> _teardown() async {
    await _inputSub?.cancel();
    _inputSub = null;
    await _connStateSub?.cancel();
    _connStateSub = null;
    final device = _device;
    _device = null;
    _txChar = null;
    _rxChar = null;
    connectedAddress = null;
    connectedName = null;
    if (device != null) {
      try {
        await device.disconnect();
      } catch (_) {}
    }
  }

  // ---- Commands -------------------------------------------------------------

  /// Sends a single newline-terminated command to the robot. No-op (returns
  /// false) when not connected. The actual BLE write happens asynchronously.
  bool sendCommand(String command) {
    final tx = _txChar;
    if (tx == null || !isConnected) return false;
    unawaited(_write(tx, ascii.encode('$command\n')));
    return true;
  }

  /// Writes bytes to [tx], chunked to the conservative 20-byte BLE payload so
  /// commands longer than one MTU still arrive intact.
  Future<void> _write(BluetoothCharacteristic tx, List<int> bytes) async {
    final withoutResponse =
        tx.properties.writeWithoutResponse && !tx.properties.write;
    const chunk = 20;
    try {
      for (var i = 0; i < bytes.length; i += chunk) {
        final end = (i + chunk < bytes.length) ? i + chunk : bytes.length;
        await tx.write(bytes.sublist(i, end), withoutResponse: withoutResponse);
      }
    } catch (e) {
      debugPrint('RobotConnection.sendCommand write failed: $e');
    }
  }

  /// Powers the motors on. START is the robot's "Power ON".
  bool powerOn() => sendCommand('START');

  /// Powers the motors off. STOP is the robot's "Power OFF".
  bool powerOff() => sendCommand('STOP');

  /// Sets the motor speed as a whole-number percentage (0–100).
  bool setSpeed(double percent) =>
      sendCommand('SPEED ${percent.round().clamp(0, 100)}');
  bool setMode(String mode) => sendCommand('MODE ${mode.toUpperCase()}');
  bool setDirection(String dir) => sendCommand('DIR ${dir.toUpperCase()}');
  bool setObstacleDetection(bool on) =>
      sendCommand('OBSTACLE ${on ? 'ON' : 'OFF'}');

  // ---- Incoming telemetry ---------------------------------------------------

  void _onBytes(List<int> data) {
    _lineBuffer.write(ascii.decode(data, allowInvalid: true));
    var text = _lineBuffer.toString();

    // Process every complete line; keep the trailing partial in the buffer.
    int newline;
    while ((newline = text.indexOf('\n')) != -1) {
      final line = text.substring(0, newline).trim();
      text = text.substring(newline + 1);
      if (line.isNotEmpty) _parseLine(line);
    }
    _lineBuffer
      ..clear()
      ..write(text);
  }

  void _parseLine(String line) {
    final fields = <String, String>{};
    try {
      if (line.startsWith('{')) {
        final decoded = jsonDecode(line);
        if (decoded is Map) {
          decoded.forEach((k, v) => fields[k.toString().toUpperCase()] =
              v.toString());
        }
      } else {
        for (final token in line.split(RegExp(r'[;,\s]+'))) {
          final sep = token.indexOf(RegExp(r'[:=]'));
          if (sep <= 0) continue;
          fields[token.substring(0, sep).toUpperCase()] =
              token.substring(sep + 1);
        }
      }
    } catch (e) {
      debugPrint('RobotConnection: unparsable telemetry "$line": $e');
      return;
    }
    if (fields.isEmpty) return;
    telemetry.value = _merge(telemetry.value, fields);
  }

  RobotTelemetry _merge(RobotTelemetry prev, Map<String, String> f) {
    bool? status;
    if (f.containsKey('STATUS')) {
      final s = f['STATUS']!.toLowerCase();
      status = !(s.contains('pause') || s.contains('stop') || s == '0');
    }

    int? row = prev.currentRow;
    int? rows = prev.totalRows;
    if (f.containsKey('ROW')) {
      final v = f['ROW']!;
      if (v.contains('/')) {
        final parts = v.split('/');
        row = int.tryParse(parts[0]) ?? row;
        rows = int.tryParse(parts[1]) ?? rows;
      } else {
        row = int.tryParse(v) ?? row;
      }
    }
    if (f.containsKey('ROWS')) rows = int.tryParse(f['ROWS']!) ?? rows;
    if (f.containsKey('TOTAL')) rows = int.tryParse(f['TOTAL']!) ?? rows;

    return prev.copyWith(
      cleaning: status,
      currentRow: row,
      totalRows: rows,
      batteryPercent: _int(f['BAT'] ?? f['BATTERY']),
      batteryHealth: _int(f['HEALTH']),
      speed: _dbl(f['SPD'] ?? f['SPEED']),
      direction: f['DIR']?.toUpperCase(),
      rain: _bool(f['RAIN']),
      edgeDistanceM: _dbl(f['EDGE']),
      obstacleDetected: _bool(f['OBST'] ?? f['OBSTACLE']),
      obstacleFrontM: _dbl(f['FRONT']),
      obstacleLeftM: _dbl(f['LEFT']),
      obstacleRightM: _dbl(f['RIGHT']),
      obstacleRearM: _dbl(f['REAR']),
    );
  }

  static int? _int(String? s) => s == null ? null : int.tryParse(s.trim());
  static double? _dbl(String? s) =>
      s == null ? null : double.tryParse(s.trim());
  static bool? _bool(String? s) {
    if (s == null) return null;
    final v = s.trim().toLowerCase();
    if (v == '1' || v == 'true' || v == 'on' || v == 'wet' || v == 'yes') {
      return true;
    }
    if (v == '0' || v == 'false' || v == 'off' || v == 'dry' || v == 'no') {
      return false;
    }
    return null;
  }
}
