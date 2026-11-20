import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'data/app_database.dart';
import 'data/models.dart';

class PerformancePage extends StatefulWidget {
  const PerformancePage({super.key, this.robotName = 'KB-R2 Roof Unit 01'});

  final String robotName;

  @override
  State<PerformancePage> createState() => _PerformancePageState();
}

class _PerformancePageState extends State<PerformancePage> {
  int _tab = 0; // 0 Monthly, 1 Quarterly, 2 Annual

  @override
  void initState() {
    super.initState();
    _recordSnapshot();
  }

  /// Saves the stats currently shown on this page as a history record.
  Future<void> _recordSnapshot() async {
    final session = PerformanceSession(
      robotName: widget.robotName,
      energyKwh: 412,
      batteryHealth: 96,
      cleaningCycles: 26,
      panelsCleaned: 1092,
      uptime: 98.4,
      runtimeHours: 7.8,
      waterUsed: 104,
      distanceKm: 3.1,
      obstaclesAvoided: 37,
      rainPauses: 4,
      edgeStops: 2,
      recordedAt: DateTime.now().millisecondsSinceEpoch,
    );
    try {
      await AppDatabase.instance.insertPerformanceSession(session);
    } catch (e) {
      debugPrint('insertPerformanceSession failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 18),
              _buildTabs(),
              const SizedBox(height: 16),
              _buildEnergyCard(),
              const SizedBox(height: 16),
              _buildBatteryCard(),
              const SizedBox(height: 12),
              _buildStatGrid(),
              const SizedBox(height: 12),
              _buildSafetyCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        InkWell(
          onTap: () => Navigator.of(context).maybePop(),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.fieldBorder),
            ),
            child: const Icon(
              Icons.arrow_back,
              color: AppColors.navy,
              size: 22,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.robotName,
              style: const TextStyle(fontSize: 14, color: AppColors.body),
            ),
            const SizedBox(height: 2),
            const Text(
              'Performance',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTabs() {
    const labels = ['Monthly', 'Quarterly', 'Annual'];
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xFFEDEFEC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _tab = i),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _tab == i ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _tab == i ? AppColors.darkGreen : AppColors.body,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEnergyCard() {
    const heights = [52.0, 74.0, 46.0, 84.0];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.heroBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ENERGY RECOVERED · OCT 2026',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.heroAccent,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: const [
                      TextSpan(
                        text: '412',
                        style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      TextSpan(
                        text: '  kWh',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.heroBadge,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '↑ 14%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 118,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 4; i++) ...[
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          height: heights[i],
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'W${i + 1}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.heroAccent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < 3) const SizedBox(width: 14),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBatteryCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Battery',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.pillGreenBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Excellent',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                'Health',
                style: TextStyle(fontSize: 15, color: AppColors.body),
              ),
              Text(
                '96%',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: 0.96,
              minHeight: 10,
              backgroundColor: const Color(0xFFE3E7E3),
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.green),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: const [
              _InfoBox(value: '28', label: 'Charge cycles'),
              SizedBox(width: 10),
              _InfoBox(value: '18%', label: 'Used / clean'),
              SizedBox(width: 10),
              _InfoBox(value: '74%', label: 'Solar charged'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatGrid() {
    return Column(
      children: const [
        Row(
          children: [
            Expanded(
              child: _StatCard(value: '26', label: 'Cleaning cycles'),
            ),
            SizedBox(width: 12),
            Expanded(
              child: _StatCard(value: '1,092', label: 'Panels cleaned'),
            ),
          ],
        ),
        SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatCard(value: '98.4%', label: 'Uptime'),
            ),
            SizedBox(width: 12),
            Expanded(
              child: _StatCard(value: '7.8 h', label: 'Runtime'),
            ),
          ],
        ),
        SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatCard(value: '104 L', label: 'Water used'),
            ),
            SizedBox(width: 12),
            Expanded(
              child: _StatCard(value: '3.1 km', label: 'Distance'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSafetyCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            'Safety events',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          SizedBox(height: 14),
          _SafetyRow(
            color: Color(0xFFE6B400),
            label: 'Obstacles avoided',
            value: '37',
          ),
          SizedBox(height: 12),
          _SafetyRow(
            color: Color(0xFF2563C9),
            label: 'Rain auto-pauses',
            value: '4',
          ),
          SizedBox(height: 12),
          _SafetyRow(color: Color(0xFFD12B2B), label: 'Edge stops', value: '2'),
        ],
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

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F6F4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.body),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 14, color: AppColors.body),
          ),
        ],
      ),
    );
  }
}

class _SafetyRow extends StatelessWidget {
  const _SafetyRow({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.circle, size: 11, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.navy,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
      ],
    );
  }
}
