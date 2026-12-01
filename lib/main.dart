import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'data/session.dart';
import 'login_page.dart';
import 'splash_page.dart';

Future<void> main() async {
  // Needed before any plugin (sqflite / shared_preferences) is touched.
  WidgetsFlutterBinding.ensureInitialized();
  // Load the persisted login session before the first frame so the splash can
  // restore the user's place.
  await Session.instance.init();
  runApp(const KleanboticsApp());
}

class KleanboticsApp extends StatelessWidget {
  const KleanboticsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kleanbotics',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.green,
          primary: AppColors.green,
        ),
      ),
      home: const SplashPage(),
    );
  }
}

class LandingPage extends StatelessWidget {
  const LandingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Header(),
              const SizedBox(height: 20),
              const _UploadCard(),
              const SizedBox(height: 18),
              const _MonitoringBadge(),
              const SizedBox(height: 16),
              _buildHeadline(),
              const SizedBox(height: 16),
              const Text(
                'Control your rooftop solar cleaning robot over '
                'Bluetooth — speed, direction and safety sensors '
                'in one place.',
                style: TextStyle(
                  fontSize: 17,
                  height: 1.45,
                  color: AppColors.body,
                ),
              ),
              const Spacer(),
              _ContinueButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeadline() {
    return RichText(
      text: const TextSpan(
        style: TextStyle(
          fontSize: 40,
          fontWeight: FontWeight.w800,
          height: 1.05,
          letterSpacing: -0.5,
        ),
        children: [
          TextSpan(
            text: 'Cleaner Panels.\n',
            style: TextStyle(color: AppColors.navy),
          ),
          TextSpan(
            text: 'Higher Possibilities.',
            style: TextStyle(color: AppColors.green),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          height: 56,
          width: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: const Color(0xFFF3F1EA),
          ),
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.all(6),
          child: Image.asset(
            'assets/images/logo.png',
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: const [
            Text(
              'Kleanbotics',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'CLEANER PANELS. BRIGHTER TOMORROW.',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: AppColors.green,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _UploadCard extends StatelessWidget {
  const _UploadCard();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: AspectRatio(
        aspectRatio: 16 / 11,
        child: Image.asset(
          'assets/images/robot.jpeg',
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }
}

class _MonitoringBadge extends StatelessWidget {
  const _MonitoringBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.pillGreenBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Text(
        'REAL-TIME MONITORING. SMARTER OPERATIONS.',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          height: 1.3,
          color: AppColors.darkGreen,
        ),
      ),
    );
  }
}

class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 62,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.darkGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: const Text(
          'Continue  →',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
