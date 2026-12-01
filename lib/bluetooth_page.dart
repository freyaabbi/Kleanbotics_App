import 'dart:async';

import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'data/app_database.dart';
import 'data/models.dart';
import 'data/robot_connection.dart';
import 'data/session.dart';
import 'logout_button.dart';
import 'main.dart' show LandingPage;
import 'solar_farm_setup_page.dart';

/// A device as seen by the live scan: name, MAC, latest signal and whether the
/// phone is already paired with it.
class _Found {
  _Found({
    required this.address,
    required this.name,
    required this.rssi,
    required this.bonded,
  });

  final String address;
  String? name;
  int rssi;
  bool bonded;

  String get label => (name == null || name!.trim().isEmpty)
      ? 'Unknown device'
      : name!.trim();

  /// Two-letter badge from the name, falling back to the MAC tail.
  String get badge {
    final n = name?.trim() ?? '';
    final letters = n.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (letters.length >= 2) return letters.substring(0, 2).toUpperCase();
    if (letters.isNotEmpty) return letters.toUpperCase();
    final mac = address.replaceAll(':', '');
    return mac.length >= 2
        ? mac.substring(mac.length - 2).toUpperCase()
        : '?';
  }
}

class BluetoothPage extends StatefulWidget {
  const BluetoothPage({super.key});

  @override
  State<BluetoothPage> createState() => _BluetoothPageState();
}

class _BluetoothPageState extends State<BluetoothPage> {
  final _service = RobotConnection.instance;

  final Map<String, _Found> _devices = {};
  StreamSubscription<RobotDevice>? _scanSub;
  StreamSubscription<bool>? _adapterSub;

  bool _adapterOn = false;
  bool _scanning = false;
  bool _connecting = false;
  String? _statusMessage;
  String? _selectedAddress;

  @override
  void initState() {
    super.initState();
    // This is the authed "home" screen — mark it so a reload returns here when
    // the user hasn't drilled into setup/control.
    Session.instance.saveRoute(AppRoute.home);
    _adapterSub = _service.onAdapterStateChanged().listen((on) {
      if (!mounted) return;
      setState(() => _adapterOn = on);
      if (on && _devices.isEmpty && !_scanning) {
        _startScan();
      }
    });
    _init();
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _adapterSub?.cancel();
    _service.stopScan();
    super.dispose();
  }

  Future<void> _init() async {
    setState(() => _statusMessage = 'Checking Bluetooth…');
    final ready = await _service.ensureReady();
    if (!mounted) return;
    _adapterOn = ready;
    if (!ready) {
      setState(() => _statusMessage =
          'Bluetooth and location permission are required to find robots.');
      return;
    }
    await _loadBonded();
    await _startScan();
  }

  Future<void> _loadBonded() async {
    try {
      final bonded = await _service.bondedDevices();
      if (!mounted) return;
      setState(() {
        for (final d in bonded) {
          _devices[d.address] = _Found(
            address: d.address,
            name: d.name,
            rssi: 0,
            bonded: true,
          );
        }
      });
    } catch (e) {
      debugPrint('bondedDevices failed: $e');
    }
  }

  Future<void> _startScan() async {
    await _scanSub?.cancel();
    setState(() {
      _scanning = true;
      _statusMessage = null;
    });

    _scanSub = _service.scan().listen(
      (result) {
        if (!mounted) return;
        final addr = result.address;
        setState(() {
          final existing = _devices[addr];
          if (existing == null) {
            _devices[addr] = _Found(
              address: addr,
              name: result.name,
              rssi: result.rssi,
              bonded: result.bonded,
            );
          } else {
            existing.rssi = result.rssi;
            if (result.bonded) existing.bonded = true;
            if (result.name != null && result.name!.trim().isNotEmpty) {
              existing.name = result.name;
            }
          }
        });
      },
      onDone: () {
        if (!mounted) return;
        setState(() => _scanning = false);
        _persistScanResults();
      },
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _scanning = false;
          _statusMessage = 'Scan failed: $e';
        });
      },
    );
  }

  Future<void> _rescan() async {
    if (!_adapterOn) {
      await _init();
      return;
    }
    await _service.stopScan();
    setState(() {
      // Keep paired devices pinned; drop stale one-off discoveries.
      _devices.removeWhere((_, d) => !d.bonded);
      _selectedAddress = null;
    });
    await _startScan();
  }

  Future<void> _persistScanResults() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final found = [
      for (final d in _sortedDevices)
        ScannedRobot(
          badge: d.badge,
          name: d.label,
          mac: d.address,
          dbm: d.rssi == 0 ? 'paired' : '${d.rssi} dBm',
          lastSeenAt: now,
        ),
    ];
    if (found.isEmpty) return;
    try {
      await AppDatabase.instance.saveScannedRobots(found);
    } catch (e) {
      debugPrint('saveScannedRobots failed: $e');
    }
  }

  List<_Found> get _sortedDevices {
    final list = _devices.values.toList();
    // Named devices first, then strongest signal.
    list.sort((a, b) {
      final an = a.name != null && a.name!.trim().isNotEmpty;
      final bn = b.name != null && b.name!.trim().isNotEmpty;
      if (an != bn) return an ? -1 : 1;
      return b.rssi.compareTo(a.rssi);
    });
    return list;
  }

  Future<void> _connectAndContinue() async {
    final addr = _selectedAddress;
    if (addr == null) return;
    final device = _devices[addr];
    if (device == null) return;

    setState(() => _connecting = true);
    // Fully tear down the live scan before connecting — leaving discovery
    // running (or its stream subscribed) makes the RFCOMM socket fail with
    // "read ret: -1". The service then waits for the radio to leave discovery.
    await _scanSub?.cancel();
    _scanSub = null;
    await _service.stopScan();
    setState(() => _scanning = false);

    final ok = await _service.connect(addr, name: device.label);
    if (!mounted) return;
    setState(() => _connecting = false);

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFFD12B2B),
          duration: const Duration(seconds: 20),
          content: Text(_service.lastError ??
              'Could not connect to ${device.label}. '
                  'Make sure the robot is on and in range.'),
        ),
      );
      return;
    }

    await Session.instance.saveRoute(
      AppRoute.setup,
      robotName: device.label,
      robotAddress: addr,
    );
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SolarFarmSetupPage(
          robotName: device.label,
          deviceAddress: addr,
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await _service.disconnect();
    await Session.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LandingPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final devices = _sortedDevices;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 20),
              Center(child: _BluetoothRadar(active: _adapterOn && _scanning)),
              const SizedBox(height: 20),
              Text(
                _adapterOn
                    ? 'Stand within 10 m of the robot. Pair it in your phone '
                        'settings first if it asks for a PIN (default 1234). '
                        '[build 8 · BLE]'
                    : 'Turn on Bluetooth to scan for nearby robots.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.body,
                ),
              ),
              const SizedBox(height: 20),
              _buildFoundRow(devices.length),
              const SizedBox(height: 12),
              Expanded(child: _buildDeviceList(devices)),
              const SizedBox(height: 12),
              _buildConnectButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final on = _adapterOn;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Text(
          'Connect robot',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: on ? AppColors.pillGreenBg : const Color(0xFFF0E7E7),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle,
                      size: 8,
                      color: on ? AppColors.green : const Color(0xFFD12B2B)),
                  const SizedBox(width: 6),
                  Text(
                    on ? 'Bluetooth on' : 'Bluetooth off',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color:
                          on ? AppColors.darkGreen : const Color(0xFFB03030),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            LogoutButton(onLogout: _logout),
          ],
        ),
      ],
    );
  }

  Widget _buildFoundRow(int count) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Text(
              '$count DEVICE${count == 1 ? '' : 'S'} FOUND',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: AppColors.green,
              ),
            ),
            if (_scanning) ...[
              const SizedBox(width: 10),
              const SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.green),
                ),
              ),
            ],
          ],
        ),
        GestureDetector(
          onTap: _scanning ? null : _rescan,
          child: Text(
            'Rescan',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _scanning ? AppColors.body : AppColors.navy,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDeviceList(List<_Found> devices) {
    if (devices.isEmpty) {
      return Center(
        child: Text(
          _statusMessage ??
              (_scanning ? 'Scanning…' : 'No devices found. Tap Rescan.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: AppColors.body),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: devices.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _buildDeviceCard(devices[i]),
    );
  }

  Widget _buildDeviceCard(_Found device) {
    final selected = device.address == _selectedAddress;
    return GestureDetector(
      onTap: () => setState(() => _selectedAddress = device.address),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.green : AppColors.fieldBorder,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                color: AppColors.pillGreenBg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                device.badge,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.darkGreen,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          device.label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                      if (device.bonded) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.pillGreenBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Paired',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.darkGreen,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    device.rssi == 0
                        ? device.address
                        : '${device.address}  ·  ${device.rssi} dBm',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontFamily: 'monospace',
                      color: AppColors.body,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _SignalBars(rssi: device.rssi),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectButton() {
    final canConnect = _selectedAddress != null && !_connecting;
    return SizedBox(
      width: double.infinity,
      height: 62,
      child: ElevatedButton(
        onPressed: canConnect ? _connectAndContinue : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.darkGreen,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFBFC9BF),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: _connecting
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Text(
                _selectedAddress == null
                    ? 'Select a robot to connect'
                    : 'Connect & continue  →',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }
}

/// Four-bar signal strength indicator derived from RSSI (dBm).
class _SignalBars extends StatelessWidget {
  const _SignalBars({required this.rssi});

  final int rssi;

  int get _level {
    if (rssi == 0) return 0; // unknown (paired, not yet seen this scan)
    if (rssi >= -55) return 4;
    if (rssi >= -67) return 3;
    if (rssi >= -80) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final level = _level;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 4; i++) ...[
          Container(
            width: 5,
            height: 8.0 + i * 5,
            decoration: BoxDecoration(
              color: i < level ? AppColors.green : const Color(0xFFDDE2DD),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          if (i != 3) const SizedBox(width: 3),
        ],
      ],
    );
  }
}

/// Animated scanning radar: ripple waves pulsing out from a Bluetooth glyph.
class _BluetoothRadar extends StatefulWidget {
  const _BluetoothRadar({required this.active});

  final bool active;

  @override
  State<_BluetoothRadar> createState() => _BluetoothRadarState();
}

class _BluetoothRadarState extends State<_BluetoothRadar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const double _size = 200;
  static const double _coreSize = 92;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (widget.active) _controller.repeat();
  }

  @override
  void didUpdateWidget(_BluetoothRadar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _size,
      height: _size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                _buildRipple((_controller.value + i / 3) % 1),
              child!,
            ],
          );
        },
        child: Container(
          width: _coreSize,
          height: _coreSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.active ? AppColors.darkGreen : const Color(0xFF9AA69A),
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.bluetooth, color: Colors.white, size: 42),
        ),
      ),
    );
  }

  Widget _buildRipple(double t) {
    final diameter = _coreSize + (_size - _coreSize) * t;
    final opacity = (1 - t) * 0.35;
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.green.withValues(alpha: opacity * 0.5),
        border: Border.all(
          color: AppColors.green.withValues(alpha: opacity),
          width: 2,
        ),
      ),
    );
  }
}