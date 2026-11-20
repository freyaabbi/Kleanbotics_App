import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'bluetooth_page.dart';
import 'data/app_database.dart';

class OtpPage extends StatefulWidget {
  const OtpPage({super.key, this.phone = '+91 98765 43210'});

  final String phone;

  @override
  State<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends State<OtpPage> {
  static const _length = 6;
  String _code = '';

  bool get _complete => _code.length == _length;

  void _onKey(String value) {
    if (_code.length < _length) {
      setState(() => _code += value);
    }
  }

  void _backspace() {
    if (_code.isNotEmpty) {
      setState(() => _code = _code.substring(0, _code.length - 1));
    }
  }

  void _clear() => setState(() => _code = '');

  Future<void> _verify() async {
    // Demo mode: any 6-digit code is accepted.
    // Persist the verified login; never let a storage error block the flow.
    try {
      await AppDatabase.instance.saveLogin(phone: widget.phone);
    } catch (e) {
      debugPrint('saveLogin failed: $e');
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BluetoothPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SquareIconButton(
                icon: Icons.arrow_back,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(height: 28),
              _buildTitle(),
              const SizedBox(height: 10),
              _buildSubtitle(),
              const SizedBox(height: 28),
              _buildBoxes(),
              const SizedBox(height: 18),
              _buildResendRow(),
              const Spacer(),
              _Keypad(onKey: _onKey, onBackspace: _backspace),
              const SizedBox(height: 20),
              _buildVerifyButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTitle() {
    return RichText(
      text: const TextSpan(
        style: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        children: [
          TextSpan(
            text: 'Verify your ',
            style: TextStyle(color: AppColors.navy),
          ),
          TextSpan(
            text: 'number',
            style: TextStyle(color: AppColors.green),
          ),
        ],
      ),
    );
  }

  Widget _buildSubtitle() {
    return Text.rich(
      TextSpan(
        style: const TextStyle(fontSize: 15, color: AppColors.body),
        children: [
          const TextSpan(text: 'Enter the 6-digit code sent to '),
          TextSpan(
            text: widget.phone,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoxes() {
    return Row(
      children: List.generate(_length, (i) {
        final filled = i < _code.length;
        final active = i == _code.length;
        Color borderColor;
        double borderWidth;
        if (filled) {
          borderColor = AppColors.green;
          borderWidth = 1.5;
        } else if (active) {
          borderColor = AppColors.darkGreen;
          borderWidth = 2;
        } else {
          borderColor = AppColors.fieldBorder;
          borderWidth = 1.5;
        }
        return Expanded(
          child: Container(
            margin: EdgeInsets.only(right: i == _length - 1 ? 0 : 8),
            height: 68,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor, width: borderWidth),
            ),
            alignment: Alignment.center,
            child: Text(
              filled ? _code[i] : '',
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildResendRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 14, color: AppColors.body),
            children: const [
              TextSpan(text: 'Resend code in '),
              TextSpan(
                text: '0:00',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ),
        GestureDetector(
          onTap: _clear,
          child: const Text(
            'Clear',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.green,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVerifyButton() {
    return SizedBox(
      width: double.infinity,
      height: 62,
      child: ElevatedButton(
        onPressed: _complete ? _verify : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.darkGreen,
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF9DBFA8),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: const Text(
          'Verify & continue  →',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey, required this.onBackspace});

  final ValueChanged<String> onKey;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    const keys = [
      '1', '2', '3',
      '4', '5', '6',
      '7', '8', '9',
      '', '0', '<',
    ];
    return Column(
      children: [
        for (var row = 0; row < 4; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                for (var col = 0; col < 3; col++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: col == 2 ? 0 : 12),
                      child: _buildKey(keys[row * 3 + col]),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildKey(String value) {
    if (value.isEmpty) {
      return const SizedBox(height: 64);
    }
    final isBackspace = value == '<';
    return SizedBox(
      height: 64,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isBackspace ? onBackspace : () => onKey(value),
          child: Center(
            child: isBackspace
                ? const Icon(Icons.backspace_outlined,
                    color: AppColors.navy, size: 24)
                : Text(
                    value,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.fieldBorder),
        ),
        child: Icon(icon, color: AppColors.navy, size: 22),
      ),
    );
  }
}
