import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'data/app_database.dart';
import 'data/models.dart';
import 'data/session.dart';
import 'robot_control_page.dart';

/// Captured after the robot scan: the operator describes the solar farm so the
/// cleaning route can be planned — panels per row, capacity and location.
class SolarFarmSetupPage extends StatefulWidget {
  const SolarFarmSetupPage({
    super.key,
    this.robotName = 'KB-R2 Roof Unit 01',
    this.deviceAddress,
  });

  final String robotName;

  /// MAC of the connected robot, carried through to the control page so it can
  /// drive the same open serial link. Null in design/preview use.
  final String? deviceAddress;

  @override
  State<SolarFarmSetupPage> createState() => _SolarFarmSetupPageState();
}

class _SolarFarmSetupPageState extends State<SolarFarmSetupPage> {
  final _capacityController = TextEditingController();

  // One text controller per row, holding that row's panel count.
  final List<TextEditingController> _rowControllers = [
    TextEditingController(text: '12'),
    TextEditingController(text: '12'),
    TextEditingController(text: '10'),
  ];

  int _capacityUnit = 1; // 0 = kW, 1 = MW
  static const _units = ['kW', 'MW'];

  // Geographical site locations the operator can pick from.
  static const _locations = [
    'Pune, Maharashtra',
    'Bengaluru, Karnataka',
    'Jaipur, Rajasthan',
    'Ahmedabad, Gujarat',
    'Chennai, Tamil Nadu',
    'Hyderabad, Telangana',
    'New Delhi, Delhi',
    'Jodhpur, Rajasthan',
  ];

  String? _selectedLocation;
  bool _detecting = false;

  @override
  void initState() {
    super.initState();
    for (final c in _rowControllers) {
      c.addListener(_onRowChanged);
    }
  }

  @override
  void dispose() {
    _capacityController.dispose();
    for (final c in _rowControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _autoDetectLocation() async {
    setState(() => _detecting = true);
    // No GPS plugin in this build — simulate a location fix.
    await Future.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    setState(() {
      _detecting = false;
      _selectedLocation = _locations.first;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.darkGreen,
        content: Text('Location detected: ${_locations.first}'),
      ),
    );
  }

  void _onRowChanged() => setState(() {});

  int get _totalPanels {
    var total = 0;
    for (final c in _rowControllers) {
      total += int.tryParse(c.text.trim()) ?? 0;
    }
    return total;
  }

  void _addRow() {
    setState(() {
      final c = TextEditingController(text: '12')..addListener(_onRowChanged);
      _rowControllers.add(c);
    });
  }

  void _removeRow(int index) {
    if (_rowControllers.length <= 1) return;
    setState(() {
      _rowControllers.removeAt(index).dispose();
    });
  }

  Future<void> _continue() async {
    final rowCounts = [
      for (final c in _rowControllers) int.tryParse(c.text.trim()) ?? 0,
    ];
    final setup = FarmSetup(
      robotName: widget.robotName,
      location: _selectedLocation ?? 'Not set',
      capacity: double.tryParse(_capacityController.text.trim()) ?? 0,
      capacityUnit: _units[_capacityUnit],
      totalPanels: _totalPanels,
      rowCount: rowCounts.length,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      panelsPerRow: rowCounts,
    );
    try {
      await AppDatabase.instance.insertFarmSetup(setup);
    } catch (e) {
      debugPrint('insertFarmSetup failed: $e');
    }
    await Session.instance.saveRoute(
      AppRoute.control,
      robotName: widget.robotName,
      robotAddress: widget.deviceAddress,
    );
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RobotControlPage(
          robotName: widget.robotName,
          deviceAddress: widget.deviceAddress,
        ),
      ),
    );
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
                    const SizedBox(height: 22),
                    _buildLocationCard(),
                    const SizedBox(height: 14),
                    _buildCapacityCard(),
                    const SizedBox(height: 14),
                    _buildRowsCard(),
                    const SizedBox(height: 14),
                    _buildLayoutPreview(),
                    const SizedBox(height: 14),
                    _buildSummaryCard(),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: _buildContinueButton(),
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
                'Solar farm setup',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tell us about the site so the robot can plan its '
                'cleaning route.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.body,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLocationCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _label('LOCATION'),
              _buildAutoDetectButton(),
            ],
          ),
          const SizedBox(height: 10),
          _buildLocationDropdown(),
        ],
      ),
    );
  }

  Widget _buildAutoDetectButton() {
    return GestureDetector(
      onTap: _detecting ? null : _autoDetectLocation,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.pillGreenBg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _detecting
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.darkGreen,
                      ),
                    ),
                  )
                : const Icon(
                    Icons.my_location,
                    size: 16,
                    color: AppColors.darkGreen,
                  ),
            const SizedBox(width: 6),
            Text(
              _detecting ? 'Detecting…' : 'Auto-detect',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.darkGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationDropdown() {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F6F4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.place_outlined, color: AppColors.green),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedLocation,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                hint: const Text(
                  'Select site location',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppColors.body,
                  ),
                ),
                icon: const Icon(
                  Icons.keyboard_arrow_down,
                  color: AppColors.body,
                ),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
                items: [
                  for (final loc in _locations)
                    DropdownMenuItem(value: loc, child: Text(loc)),
                ],
                onChanged: (v) => setState(() => _selectedLocation = v),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapacityCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('INSTALLED CAPACITY'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _textField(
                  controller: _capacityController,
                  hint: '0.00',
                  icon: Icons.bolt_outlined,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              _unitToggle(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _unitToggle() {
    return Container(
      height: 54,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F6F4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _units.length; i++)
            GestureDetector(
              onTap: () => setState(() => _capacityUnit = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _capacityUnit == i
                      ? AppColors.pillGreenBg
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _units[i],
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _capacityUnit == i
                        ? AppColors.darkGreen
                        : AppColors.body,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRowsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _label('PANELS PER ROW'),
              Text(
                '${_rowControllers.length} rows',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Enter how many panels sit in each row.',
            style: TextStyle(fontSize: 14, color: AppColors.body),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _rowControllers.length; i++) ...[
            _buildRowField(i),
            if (i != _rowControllers.length - 1) const SizedBox(height: 10),
          ],
          const SizedBox(height: 14),
          _buildAddRowButton(),
        ],
      ),
    );
  }

  Widget _buildRowField(int index) {
    return Row(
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
            '${index + 1}',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.darkGreen,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _textField(
            controller: _rowControllers[index],
            hint: 'Panels in row ${index + 1}',
            icon: Icons.grid_view_rounded,
            keyboardType: TextInputType.number,
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: _rowControllers.length > 1 ? () => _removeRow(index) : null,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              Icons.remove_circle_outline,
              size: 24,
              color: _rowControllers.length > 1
                  ? AppColors.body
                  : const Color(0xFFCBD2CB),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAddRowButton() {
    return GestureDetector(
      onTap: _addRow,
      child: Container(
        height: 48,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF4F6F4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.fieldBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.add, size: 20, color: AppColors.darkGreen),
            SizedBox(width: 6),
            Text(
              'Add row',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.darkGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLayoutPreview() {
    final counts = [
      for (final c in _rowControllers) int.tryParse(c.text.trim()) ?? 0,
    ];
    var maxCount = 0;
    for (final n in counts) {
      if (n > maxCount) maxCount = n;
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _label('LAYOUT PREVIEW'),
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PanelSwatch(),
                  SizedBox(width: 6),
                  Text(
                    'Solar panel',
                    style: TextStyle(fontSize: 12.5, color: AppColors.body),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (maxCount == 0)
            const Text(
              'Enter panels per row to see the layout.',
              style: TextStyle(fontSize: 14, color: AppColors.body),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                const labelWidth = 32.0;
                const gap = 3.0;
                final avail = constraints.maxWidth - labelWidth;
                final tile = ((avail - gap * (maxCount - 1)) / maxCount)
                    .clamp(3.0, 22.0);
                final tileH = (tile * 0.8).clamp(6.0, 18.0);

                return Column(
                  children: [
                    for (var r = 0; r < counts.length; r++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: labelWidth,
                              child: Text(
                                'R${r + 1}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.body,
                                ),
                              ),
                            ),
                            for (var p = 0; p < counts[r]; p++) ...[
                              Container(
                                width: tile,
                                height: tileH,
                                decoration: BoxDecoration(
                                  color: AppColors.heroBg,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              if (p != counts[r] - 1)
                                const SizedBox(width: gap),
                            ],
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      width: double.infinity,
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
                  'TOTAL PANELS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: AppColors.heroAccent,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$_totalPanels panels',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'ACROSS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: AppColors.heroAccent,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${_rowControllers.length} rows',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildContinueButton() {
    return SizedBox(
      width: double.infinity,
      height: 62,
      child: ElevatedButton(
        onPressed: _continue,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.darkGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: const Text(
          'Continue to controls  →',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  // ---- Shared styling helpers (match the rest of the app) ----

  Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: AppColors.body,
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: AppColors.navy,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          color: AppColors.body,
        ),
        prefixIcon: Icon(icon, color: AppColors.green),
        filled: true,
        fillColor: const Color(0xFFF4F6F4),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.fieldBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.green, width: 1.6),
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      child: child,
    );
  }
}

/// Small legend square matching a panel tile in the layout preview.
class _PanelSwatch extends StatelessWidget {
  const _PanelSwatch();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 11,
      decoration: BoxDecoration(
        color: AppColors.heroBg,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}