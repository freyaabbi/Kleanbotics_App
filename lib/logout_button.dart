import 'package:flutter/material.dart';

/// Compact logout control shared by the authed screens. Confirms first, since
/// logging out drops the robot link and the user's place.
class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key, required this.onLogout});

  /// Called once the user confirms. Typically clears the session and returns
  /// to the landing page.
  final Future<void> Function() onLogout;

  Future<void> _confirm(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You will need to log in again. The robot will be disconnected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFB03030)),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok == true) await onLogout();
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _confirm(context),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF0E7E7),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.logout, size: 15, color: Color(0xFFB03030)),
            SizedBox(width: 6),
            Text(
              'Log out',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFFB03030),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
