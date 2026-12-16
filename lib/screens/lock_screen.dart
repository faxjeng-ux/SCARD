import 'package:flutter/material.dart';
import '../services/security_service.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _status = SecurityService.instance.lockReason;

  Future<void> _unlock() async {
    final ok = await SecurityService.instance.authenticateAndUnlock();
    if (!ok && mounted) {
      setState(() => _status = '驗證未通過，請重試');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tampered = SecurityService.instance.timeTamperDetected;

    return Scaffold(
      backgroundColor: const Color(0xFF0D2B4E),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  tampered
                      ? Icons.warning_amber_rounded
                      : Icons.verified_user_outlined,
                  size: 72,
                  color: tampered
                      ? const Color(0xFFEF4444)
                      : const Color(0xFFF59E0B),
                ),
                const SizedBox(height: 20),
                const Text(
                  'S-CARD 崇瑋名片通',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Precision Manufacturing · Connected Worldwide',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 28),
                Text(
                  _status,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: tampered ? const Color(0xFFFCA5A5) : Colors.white70,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    foregroundColor: const Color(0xFF0D2B4E),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 14,
                    ),
                  ),
                  onPressed: _unlock,
                  icon: const Icon(Icons.fingerprint),
                  label: const Text(
                    '生物辨識 / 密碼解鎖',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
