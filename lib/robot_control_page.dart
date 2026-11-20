import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'data/robot_connection.dart';
import 'performance_page.dart';

class RobotControlPage extends StatefulWidget {
  const RobotControlPage({
    super.key,
    this.robotName = 'KB-R2 Roof Unit 01',
    this.deviceAddress,
  });

  final String robotName;

  /// MAC of the robot to drive. When null the page runs in a disconnected
  /// preview mode (controls still move but no commands are sent).
  final String? deviceAddress;

  @override
  State<RobotControlPage> createState() => _RobotControlPageState();
}

class _RobotControlPageState extends State<RobotControlPage> {
  final _service = RobotConnection.instance;

  bool _paused = false;
  double _speed = 0.72;
  int _speedMode = 1; // 0 = Eco, 1 = Normal, 2 = Max
  String _direction = 'FORWARD';
  bool _obstacleOn = true;

  static const _presets = [0.40, 0.72, 1.10];

  @override
  void initState() {
    super.initState();
    _service.linkState.addListener(_onServiceChanged);
    _service.telemetry.addListener(_onServiceChanged);
    // If the link dropped between screens, try to re-open it quietly.
    final addr = widget.deviceAddress;
    if (addr != null && !_service.isConnected) {
      _service.connect(addr, name: widget.robotName);
    }
  }

  @override
  void dispose() {
    _service.linkState.removeListener(_onServiceChanged);
    _service.telemetry.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  RobotTelemetry get _t => _service.telemetry.value;
  bool get _connected => _service.linkState.value == RobotLinkState.connected;

  /// "Cleaning · Row 3 of 6", using live telemetry where the robot reports it
  /// and falling back to the local pause state / "—" otherwise.
  String get _statusLine {
    final state = _t.updatedAt != null
        ? (_t.cleaning ? 'Cleaning' : 'Paused')
        : (_paused ? 'Paused' : 'Cleaning');
    if (_t.currentRow != null && _t.totalRows != null) {
      return '$state · Row ${_t.currentRow} of ${_t.totalRows}';
    }
    return state;
  }

  String _range(double? m) => m != null ? '${m.toStringAsFixed(1)} m' : '—';

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _service.pause();
    } else {
      _service.resume();
    }
  }

  void _setMode(int mode) {
    setState(() {
      _speedMode = mode;
      _speed = _presets[mode];
    });
    _service.setSpeed(_speed);
    _service.setMode(const ['ECO', 'NORMAL', 'MAX'][mode]);
  }

  void _onSpeedChanged(double value) {
    setState(() {
      _speed = value;
      if (value <= 0.55) {
        _speedMode = 0;
      } else if (value <= 0.9) {
        _speedMode = 1;
      } else {
        _speedMode = 2;
      }
    });
  }

  // HC-05 is a slow link, so push the final speed on release rather than
  // flooding it on every drag frame.
  void _onSpeedChangeEnd(double value) => _service.setSpeed(value);

  void _setDirection(String dir) {
    setState(() => _direction = dir);
    _service.setDirection(dir);
  }

  void _setObstacle(bool on) {
    setState(() => _obstacleOn = on);
    _service.setObstacleDetection(on);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 16),
                    _buildStatusCard(),
                    const SizedBox(height: 14),
                    _buildSpeedCard(),
                    const SizedBox(height: 14),
                    _buildDirectionCard(),
                    const SizedBox(height: 12),
                    _buildSensorRow(),
                    const SizedBox(height: 12),
                    _buildObstacleCard(),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: _buildPerformanceButton(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.robotName,
                style: const TextStyle(fontSize: 14, color: AppColors.body),
              ),
              const SizedBox(height: 2),
              const Text(
                'Robot control',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle,
                    size: 8,
                    color:
                        _connected ? AppColors.green : const Color(0xFFD12B2B)),
                const SizedBox(width: 6),
                Text(
                  _connected ? 'Connected' : 'Disconnected',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _connected
                        ? AppColors.darkGreen
                        : const Color(0xFFB03030),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _t.batteryPercent != null
                  ? 'Battery ${_t.batteryPercent}%'
                  : 'Battery —',
              style: const TextStyle(fontSize: 13, color: AppColors.body),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatusCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.heroBg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'STATUS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: AppColors.heroAccent,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _statusLine,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: _togglePause,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _paused ? 'Resume' : 'Pause',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Speed',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              Text(
                '${_speed.toStringAsFixed(2)} m/s',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.darkGreen,
              inactiveTrackColor: const Color(0xFFDDE2DD),
              thumbColor: AppColors.darkGreen,
              overlayColor: AppColors.green.withValues(alpha: 0.15),
              trackHeight: 5,
            ),
            child: Slider(
              min: 0.2,
              max: 1.2,
              value: _speed,
              onChanged: _onSpeedChanged,
              onChangeEnd: _onSpeedChangeEnd,
            ),
          ),
          Row(
            children: [
              _segment('Eco', 0),
              const SizedBox(width: 10),
              _segment('Normal', 1),
              const SizedBox(width: 10),
              _segment('Max', 2),
            ],
          ),
        ],
      ),
    );
  }

  Widget _segment(String label, int mode) {
    final selected = _speedMode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () => _setMode(mode),
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.pillGreenBg : const Color(0xFFF4F6F4),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.darkGreen : AppColors.body,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDirectionCard() {
    return _card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildDpad(),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Direction',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.pillGreenBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CMD  ›',
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: AppColors.darkGreen,
                        ),
                      ),
                      Text(
                        _direction,
                        style: const TextStyle(
                          fontSize: 15,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                          color: AppColors.darkGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Tap an arrow to drive along the panel row.',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: AppColors.body,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDpad() {
    return SizedBox(
      width: 196,
      height: 180,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _arrow(Icons.arrow_drop_up, 'FORWARD', primary: true),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _arrow(Icons.arrow_left, 'LEFT'),
              const SizedBox(width: 8),
              _stopButton(),
              const SizedBox(width: 8),
              _arrow(Icons.arrow_right, 'RIGHT'),
            ],
          ),
          _arrow(Icons.arrow_drop_down, 'BACKWARD'),
        ],
      ),
    );
  }

  Widget _arrow(IconData icon, String dir, {bool primary = false}) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: GestureDetector(
        onTap: () => _setDirection(dir),
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: primary ? AppColors.darkGreen : const Color(0xFFF1F3F1),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            icon,
            size: 34,
            color: primary ? Colors.white : AppColors.darkGreen,
          ),
        ),
      ),
    );
  }

  Widget _stopButton() {
    return GestureDetector(
      onTap: () => _setDirection('STOP'),
      child: Container(
        width: 56,
        height: 56,
        decoration: const BoxDecoration(
          color: Color(0xFFD12B2B),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Text(
          'STOP',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildSensorRow() {
    // IntrinsicHeight gives the Row a bounded height so `stretch` can make both
    // mini-cards equal height without demanding infinite height inside the
    // surrounding vertical scroll view.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _miniCard(
              label: 'RAIN SENSOR',
              value: _t.rain ? 'Rain' : 'Dry',
              hint: _t.rain ? 'Cleaning paused for rain' : 'Conditions dry',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _miniCard(
              label: 'PANEL EDGE',
              value: _t.edgeDistanceM != null
                  ? 'Safe · ${_t.edgeDistanceM!.toStringAsFixed(1)} m'
                  : 'Safe',
              hint: 'Cliff sensors active',
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniCard({
    required String label,
    required String value,
    required String hint,
  }) {
    return _card(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.body,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hint,
            style: const TextStyle(fontSize: 13, color: AppColors.body),
          ),
        ],
      ),
    );
  }

  Widget _buildObstacleCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Obstacle detection',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _obstacleOn ? 'Path clear' : 'Detection off',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.green,
                    ),
                  ),
                ],
              ),
              _Toggle(
                value: _obstacleOn,
                onChanged: _setObstacle,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _RangeBox(value: _range(_t.obstacleFrontM), label: 'Front'),
              const SizedBox(width: 10),
              _RangeBox(value: _range(_t.obstacleLeftM), label: 'Left'),
              const SizedBox(width: 10),
              _RangeBox(value: _range(_t.obstacleRightM), label: 'Right'),
              const SizedBox(width: 10),
              _RangeBox(value: _range(_t.obstacleRearM), label: 'Rear'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPerformanceButton() {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: OutlinedButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PerformancePage(robotName: widget.robotName),
          ),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.darkGreen,
          side: const BorderSide(color: AppColors.fieldBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: const Text(
          'View performance stats  →',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      child: child,
    );
  }
}

/// Lightweight toggle that avoids the Material Switch transform glitch.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 56,
        height: 32,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: value ? AppColors.green : const Color(0xFFCBD2CB),
          borderRadius: BorderRadius.circular(20),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 26,
            height: 26,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _RangeBox extends StatelessWidget {
  const _RangeBox({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F6F4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppColors.body),
            ),
          ],
        ),
      ),
    );
  }
}
