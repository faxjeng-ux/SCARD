import 'dart:async';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'security_service.dart';

/// S-CARD v2.8.2：前景體感捷徑與翻面防窺偵測服務（Android & iOS 通用）
/// 僅在 App 處於前景且未鎖定時啟用，退到背景或雙開關皆關閉時自動停止監聽。
class MotionShortcutService {
  MotionShortcutService._();
  static final MotionShortcutService instance = MotionShortcutService._();

  StreamSubscription<UserAccelerometerEvent>? _shakeSub;
  StreamSubscription<AccelerometerEvent>? _flipSub;

  VoidCallback? _onShakeTriggered;
  VoidCallback? _onFlipLockTriggered;

  bool _isResumed = true;
  DateTime _lastShakePeak = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastShakeTrigger = DateTime.fromMillisecondsSinceEpoch(0);
  int _shakePeakCount = 0;

  Timer? _flipDebounceTimer;
  bool _wasFaceDown = false;

  void configure({
    required VoidCallback onShakeTriggered,
    required VoidCallback onFlipLockTriggered,
  }) {
    _onShakeTriggered = onShakeTriggered;
    _onFlipLockTriggered = onFlipLockTriggered;
    syncState();
  }

  void setAppResumed(bool resumed) {
    _isResumed = resumed;
    syncState();
  }

  void syncState() {
    final sec = SecurityService.instance;
    final shouldListen = _isResumed && !sec.isLocked;

    if (shouldListen && sec.shakeToQrEnabled) {
      _startShakeListener();
    } else {
      _stopShakeListener();
    }

    if (shouldListen && sec.flipToLockEnabled) {
      _startFlipListener();
    } else {
      _stopFlipListener();
    }
  }

  void _startShakeListener() {
    if (_shakeSub != null) return;
    _shakeSub = userAccelerometerEventStream().listen(
      (event) {
        final sec = SecurityService.instance;
        if (!sec.shakeToQrEnabled || sec.isLocked || !_isResumed) return;

        final threshold =
            sec.shakeSensitivity == SecurityService.shakeSensFirm ? 20.0 : 14.0;
        final mag = sqrt(
          event.x * event.x + event.y * event.y + event.z * event.z,
        );
        if (mag < threshold) return;

        final now = DateTime.now();
        if (now.difference(_lastShakeTrigger).inMilliseconds < 1500) return;

        final sinceLastPeak = now.difference(_lastShakePeak).inMilliseconds;
        if (sinceLastPeak < 140) return;

        if (sinceLastPeak <= 800) {
          _shakePeakCount++;
        } else {
          _shakePeakCount = 1;
        }
        _lastShakePeak = now;

        if (_shakePeakCount >= 2) {
          _shakePeakCount = 0;
          _lastShakeTrigger = now;
          HapticFeedback.mediumImpact();
          _onShakeTriggered?.call();
        }
      },
      onError: (_) => _stopShakeListener(),
      cancelOnError: false,
    );
  }

  void _stopShakeListener() {
    _shakeSub?.cancel();
    _shakeSub = null;
    _shakePeakCount = 0;
  }

  void _startFlipListener() {
    if (_flipSub != null) return;
    _flipSub = accelerometerEventStream().listen(
      (event) {
        final sec = SecurityService.instance;
        if (!sec.flipToLockEnabled || sec.isLocked || !_isResumed) return;

        final isFaceDown =
            event.z <= -8.5 && event.x.abs() <= 3.0 && event.y.abs() <= 3.0;

        if (isFaceDown && !_wasFaceDown) {
          _wasFaceDown = true;
          _flipDebounceTimer?.cancel();
          final delayMs = sec.flipLockDelaySec == 2 ? 2000 : 300;
          _flipDebounceTimer = Timer(Duration(milliseconds: delayMs), () {
            if (_wasFaceDown &&
                SecurityService.instance.flipToLockEnabled &&
                !SecurityService.instance.isLocked &&
                _isResumed) {
              HapticFeedback.lightImpact();
              _onFlipLockTriggered?.call();
            }
          });
        } else if (!isFaceDown && event.z > -6.0) {
          _wasFaceDown = false;
          _flipDebounceTimer?.cancel();
        }
      },
      onError: (_) => _stopFlipListener(),
      cancelOnError: false,
    );
  }

  void _stopFlipListener() {
    _flipSub?.cancel();
    _flipSub = null;
    _flipDebounceTimer?.cancel();
    _flipDebounceTimer = null;
    _wasFaceDown = false;
  }

  void dispose() {
    _stopShakeListener();
    _stopFlipListener();
  }
}
