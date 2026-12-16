import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/business_card.dart';
import '../services/security_service.dart';
import '../widgets/watermark_overlay.dart';

/// 橫向全螢幕名片檢視器（支援雙指縮放、正反面切換、一鍵撥號/複製電話、無圖顯示橫式電子名片，相容 Android / iOS）
class CardFullscreenViewer extends StatefulWidget {
  final BusinessCard card;
  final bool initialBack;

  const CardFullscreenViewer({
    super.key,
    required this.card,
    this.initialBack = false,
  });

  @override
  State<CardFullscreenViewer> createState() => _CardFullscreenViewerState();
}

class _CardFullscreenViewerState extends State<CardFullscreenViewer> {
  late bool _showBack;

  @override
  void initState() {
    super.initState();
    _showBack = widget.initialBack;
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frontExists = widget.card.imagePath.isNotEmpty &&
        File(widget.card.imagePath).existsSync();
    final backExists = widget.card.backImagePath.isNotEmpty &&
        File(widget.card.backImagePath).existsSync();

    String activePath = '';
    if (_showBack && backExists) {
      activePath = widget.card.backImagePath;
    } else if (frontExists) {
      activePath = widget.card.imagePath;
    } else if (backExists) {
      activePath = widget.card.backImagePath;
    }

    final sec = SecurityService.instance;
    final tel = widget.card.mobile.isNotEmpty
        ? widget.card.mobile
        : widget.card.phone;

    return Scaffold(
      backgroundColor: Colors.black,
      body: OrientationBuilder(
        builder: (context, orientation) {
          final content = Stack(
            children: [
              Positioned.fill(
                child: WatermarkOverlay(
                  enabled: widget.card.isCompany,
                  text: sec.watermarkText,
                  child: activePath.isNotEmpty
                      ? InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 4.5,
                          child: Center(
                            child: Image.file(
                              File(activePath),
                              fit: BoxFit.contain,
                            ),
                          ),
                        )
                      : _buildDigitalLandscapeCard(widget.card),
                ),
              ),
              Positioned(
                top: 14,
                right: 16,
                child: SafeArea(
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(),
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      tooltip: '關閉全螢幕',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ),
              ),
              if ((frontExists && backExists) || tel.isNotEmpty)
                Positioned(
                  bottom: 14,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (frontExists && backExists) ...[
                            _sideChip(
                              label: '正面',
                              active: !_showBack,
                              onTap: () => setState(() => _showBack = false),
                            ),
                            const SizedBox(width: 4),
                            _sideChip(
                              label: '背面',
                              active: _showBack,
                              onTap: () => setState(() => _showBack = true),
                            ),
                          ],
                          if (frontExists && backExists && tel.isNotEmpty)
                            Container(
                              width: 1,
                              height: 18,
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              color: Colors.white24,
                            ),
                          if (tel.isNotEmpty) ...[
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFF59E0B),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => launchUrl(Uri.parse('tel:$tel')),
                              icon: const Icon(Icons.call, size: 16),
                              label: const Text(
                                '撥號',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: tel));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('已複製電話：$tel')),
                                );
                              },
                              icon: const Icon(Icons.copy, size: 15),
                              label: const Text(
                                '複製',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );

          // 若 iOS 使用者開啟系統直向鎖定，透過 RotatedBox 確保依舊橫向滿版
          if (orientation == Orientation.portrait) {
            return RotatedBox(quarterTurns: 1, child: content);
          }
          return content;
        },
      ),
    );
  }

  Widget _sideChip({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFF59E0B) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFF0D2B4E) : Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildDigitalLandscapeCard(BusinessCard card) {
    final phone = card.mobile.isNotEmpty ? card.mobile : card.phone;
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 330),
        margin: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0D2B4E), Color(0xFF163F70)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    card.company.isNotEmpty ? card.company : '崇瑋企業名片庫',
                    style: const TextStyle(
                      color: Color(0xFFF59E0B),
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (card.plantBadge.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      card.plantBadge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  card.name.isNotEmpty ? card.name : '未命名聯絡人',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (card.title.isNotEmpty || card.department.isNotEmpty)
                  Text(
                    [card.department, card.title]
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (phone.isNotEmpty)
                  Text(
                    'TEL：$phone',
                    style: const TextStyle(color: Colors.white, fontSize: 14.5),
                  ),
                if (card.email.isNotEmpty)
                  Text(
                    'Email：${card.email}',
                    style: const TextStyle(color: Colors.white, fontSize: 14.5),
                  ),
                if (card.address.isNotEmpty)
                  Text(
                    card.address,
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 搖一搖快捷開啟個人名片畫面：優先顯示已上傳之實體名片，無圖則顯示 QR Code，並自動提高螢幕亮度
class QuickMyCardScreen extends StatefulWidget {
  const QuickMyCardScreen({super.key});

  @override
  State<QuickMyCardScreen> createState() => _QuickMyCardScreenState();
}

class _QuickMyCardScreenState extends State<QuickMyCardScreen> {
  late bool _showQrMode;
  late bool _hasPhysicalCard;

  @override
  void initState() {
    super.initState();
    final path = SecurityService.instance.myCardImagePath;
    _hasPhysicalCard = path.isNotEmpty && File(path).existsSync();
    _showQrMode = !_hasPhysicalCard;
    _boostBrightness();
  }

  Future<void> _boostBrightness() async {
    try {
      await ScreenBrightness().setApplicationScreenBrightness(0.95);
    } catch (_) {}
  }

  @override
  void dispose() {
    ScreenBrightness().resetApplicationScreenBrightness().catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sec = SecurityService.instance;
    final card = sec.buildMyPersonalCard();
    final vcardData = card.toVCard();

    return Scaffold(
      backgroundColor: _showQrMode ? Colors.white : Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: _showQrMode || !_hasPhysicalCard
                  ? _buildQrContent(card, vcardData)
                  : InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 4.0,
                      child: Center(
                        child: Image.file(
                          File(sec.myCardImagePath),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: Material(
                color: _showQrMode ? Colors.black12 : Colors.black54,
                shape: const CircleBorder(),
                child: IconButton(
                  icon: Icon(
                    Icons.close,
                    color: _showQrMode ? const Color(0xFF0D2B4E) : Colors.white,
                  ),
                  tooltip: '關閉',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            if (_hasPhysicalCard)
              Positioned(
                bottom: 20,
                right: 20,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0D2B4E),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => setState(() => _showQrMode = !_showQrMode),
                  icon: Icon(
                    _showQrMode ? Icons.credit_card : Icons.qr_code_2,
                  ),
                  label: Text(_showQrMode ? '查看實體名片' : '切換 QR Code'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQrContent(BusinessCard card, String vcardData) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              '請掃描匯入 S-CARD / 手機通訊錄',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0D2B4E),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              card.name.isEmpty ? 'SWICO 同仁' : card.name,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Colors.black,
              ),
            ),
            if (card.plantBadge.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [card.plantBadge, card.department, card.title]
                    .where((e) => e.isNotEmpty)
                    .join(' · '),
                style: TextStyle(fontSize: 13.5, color: Colors.grey.shade700),
              ),
            ],
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: QrImageView(
                data: vcardData,
                version: QrVersions.auto,
                size: 270,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '再搖一次手機即可返回名片庫',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}
