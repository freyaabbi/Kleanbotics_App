import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial_plus/flutter_bluetooth_serial_plus.dart';

/// Lifecycle of the serial link to the robot, surfaced to the UI.
enum RobotLinkState { disconnected, connecting, connected }

/// A live snapshot of everything the robot reports over its HC-05 serial link.
///
/// Every field is nullable where the robot might not report it yet, so the UI
/// can show a placeholder until the first telemetry line arrives. Values are
/// parsed from the robot's own UART output — see [RobotConnection] for the
/// expected wire format.
@immutable
class RobotTelemetry {
  const RobotTelemetry({
    this.cleaning = true,
    this.currentRow,
    this.totalRows,
    this.batteryPercent,
    this.batteryHealth,
    this.speed,
    this.direction,
    this.rain = false,
    this.edgeDistanceM,
    this.obstacleDetection = true,
    this.obstacleFrontM,
    this.obstacleLeftM,
    this.obstacleRightM,
    this.obstacleRearM,
    this.updatedAt,
  });

  final bool cleaning; // false => paused
  final int? currentRow;
  final int? totalRows;
  final int? batteryPercent;
  final int? batteryHealth;
  final double? speed; // m/s
  final String? direction; // FORWARD/BACKWARD/LEFT/RIGHT/STOPPED
  final bool rain;
  final double? edgeDistanceM;
  final bool obstacleDetection;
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
    bool? obstacleDetection,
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
      obstacleDetection: obstacleDetection ?? this.obstacleDetection,
      obstacleFrontM: obstacleFrontM ?? this.obstacleFrontM,
      obstacleLeftM: obstacleLeftM ?? this.obstacleLeftM,
      obstacleRightM: obstacleRightM ?? this.obstacleRightM,
      obstacleRearM: obstacleRearM ?? this.obstacleRearM,
      updatedAt: DateTime.now(),
    );
  }
}

/// Single owner of the Bluetooth Classic (SPP) link to the robot.
///
/// The robot is an STM32 bridged to the phone by an HC-05 module, so the link
/// is a plain two-way byte stream — whatever the STM32 prints over its UART
/// arrives here, and whatever we send goes straight to the STM32's RX.
///
/// ## Wire format this service speaks
///
/// Commands sent to the robot (newline-terminated ASCII):
///   PAUSE / RESUME
///   SPEED [m/s]          e.g. "SPEED 0.72"
///   MODE ECO|NORMAL|MAX
///   DIR FORWARD|BACKWARD|LEFT|RIGHT|STOP
///   OBSTACLE ON|OFF
///
/// Telemetry read from the robot (one reading per line, '\n' terminated).
/// Either a JSON object, or `KEY:VALUE` tokens separated by `;`, `,` or space:
///   STATUS:cleaning;ROW:3/6;BAT:82;SPD:0.72;RAIN:0;EDGE:1.4;
///   FRONT:1.5;LEFT:1.2;RIGHT:0.9;REAR:2.0;OBST:1
/// Recognised keys: STATUS, ROW (`n/m` or ROW + ROWS/TOTAL), BAT/BATTERY,
/// HEALTH, SPD/SPEED, DIR, RAIN, EDGE, OBST/OBSTACLE, FRONT, LEFT, RIGHT, REAR.
/// Unknown keys are ignored, so the firmware can add fields freely.
class RobotConnection {
  RobotConnection._();
  static final RobotConnection instance = RobotConnection._();

  final FlutterBluetoothSerial _bt = FlutterBluetoothSerial.instance;

  final ValueNotifier<RobotLinkState> linkState =
      ValueNotifier(RobotLinkState.disconnected);
  final ValueNotifier<RobotTelemetry> telemetry =
      ValueNotifier(const RobotTelemetry());

  BluetoothConnection? _connection;
  StreamSubscription<Uint8List>? _inputSub;
  final StringBuffer _lineBuffer = StringBuffer();

  String? connectedAddress;
  String? connectedName;

  bool get isConnected => _connection?.isConnected ?? false;

  // ---- Adapter / permissions -----------------------------------------------

  Future<bool> ensureReady() async {
    final granted = await _bt.ensurePermissions();
    if (!granted) return false;
    if (!(await _bt.isEnabled ?? false)) {
      await _bt.requestEnable();
    }
    return await _bt.isEnabled ?? false;
  }

  Future<BluetoothState> adapterState() => _bt.state;
  Stream<BluetoothState> onAdapterStateChanged() => _bt.onStateChanged();

  // ---- Discovery ------------------------------------------------------------

  /// Devices already paired with this phone. Shown immediately so a previously
  /// paired robot appears before a fresh scan completes.
  Future<List<BluetoothDevice>> bondedDevices() => _bt.getBondedDevices();

  /// Live discovery of nearby Classic devices. Each result carries the device
  /// (name, address, bonded) and a fresh RSSI.
  Stream<BluetoothDiscoveryResult> scan() => _bt.startDiscovery();

  Future<void> stopScan() async {
    if (await _bt.isDiscovering ?? false) {
      await _bt.cancelDiscovery();
    }
  }

  // ---- Connect / disconnect -------------------------------------------------

  /// Connects to [address], pairing first (PIN defaults to the HC-05 factory
  /// `1234`) if the device isn't already bonded. Returns true once the serial
  /// stream is open.
  Future<bool> connect(
    String address, {
    String? name,
    String pin = '1234',
  }) async {
    if (linkState.value == RobotLinkState.connecting) return false;
    linkState.value = RobotLinkState.connecting;
    try {
      await stopScan();

      final bondState = await _bt.getBondStateForAddress(address);
      if (!bondState.isBonded) {
        await _bt.bondDeviceAtAddress(address, pin: pin);
      }

      final connection = await BluetoothConnection.toAddress(address);
      _connection = connection;
      connectedAddress = address;
      connectedName = name;
      _lineBuffer.clear();

      _inputSub = connection.input.listen(
        _onBytes,
        onDone: _handleDropped,
        onError: (_) => _handleDropped(),
        cancelOnError: true,
      );

      linkState.value = RobotLinkState.connected;
      return true;
    } catch (e) {
      debugPrint('RobotConnection.connect failed: $e');
      await _teardown();
      linkState.value = RobotLinkState.disconnected;
      return false;
    }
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
    try {
      await _connection?.close();
    } catch (_) {}
    _connection?.dispose();
    _connection = null;
    connectedAddress = null;
    connectedName = null;
  }

  // ---- Commands -------------------------------------------------------------

  /// Sends a single newline-terminated command to the robot. No-op (returns
  /// false) when not connected.
  bool sendCommand(String command) {
    final conn = _connection;
    if (conn == null || !conn.isConnected) return false;
    try {
      conn.output.add(Uint8List.fromList(ascii.encode('$command\n')));
      return true;
    } catch (e) {
      debugPrint('RobotConnection.sendCommand failed: $e');
      return false;
    }
  }

  bool pause() => sendCommand('PAUSE');
  bool resume() => sendCommand('RESUME');
  bool setSpeed(double mps) => sendCommand('SPEED ${mps.toStringAsFixed(2)}');
  bool setMode(String mode) => sendCommand('MODE ${mode.toUpperCase()}');
  bool setDirection(String dir) => sendCommand('DIR ${dir.toUpperCase()}');
  bool setObstacleDetection(bool on) =>
      sendCommand('OBSTACLE ${on ? 'ON' : 'OFF'}');

  // ---- Incoming telemetry ---------------------------------------------------

  void _onBytes(Uint8List data) {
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
      obstacleDetection: _bool(f['OBST'] ?? f['OBSTACLE']),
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