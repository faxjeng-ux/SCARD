import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/business_card.dart';
import '../services/backup_service.dart';
import '../services/scard_cloud_sync.dart';
import '../services/security_service.dart';
import '../services/update_service.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback? onProfileSaved;
  const SettingsScreen({super.key, this.onProfileSaved});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _security = SecurityService.instance;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _updateUrlCtrl;
  late final TextEditingController _ollamaCtrl;
  late final TextEditingController _syncCtrl;
  late final TextEditingController _cloudPasswordCtrl;
  late String _selectedRole;
  late String _selectedPlant;
  late String _selectedTemplate;
  late bool _lockEnabled;
  late bool _shakeToQrEnabled;
  late String _shakeSensitivity;
  late bool _flipToLockEnabled;
  late int _flipLockDelaySec;
  late int _backupIntervalDays;
  List<File> _localBackups = [];
  String _versionLabel = '載入中...';
  String? _emailError;
  bool _busyBackup = false;
  bool _busyCloudSync = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: _security.employeeName);
    _titleCtrl = TextEditingController(text: _security.employeeTitle);
    _phoneCtrl = TextEditingController(text: _security.employeePhone);
    _emailCtrl = TextEditingController(text: _security.employeeEmail);
    _updateUrlCtrl = TextEditingController(text: _security.updateManifestUrl);
    _ollamaCtrl = TextEditingController(text: _security.ollamaEndpoint);
    _syncCtrl = TextEditingController(text: _security.syncEndpoint);
    _cloudPasswordCtrl = TextEditingController();
    _selectedRole = _security.role;
    _selectedPlant = BusinessCard.swicoPlants.contains(_security.employeePlant)
        ? _security.employeePlant
        : BusinessCard.swicoPlants.first;
    _selectedTemplate = _security.themeTemplate;
    _lockEnabled = _security.lockEnabled;
    _shakeToQrEnabled = _security.shakeToQrEnabled;
    _shakeSensitivity = _security.shakeSensitivity;
    _flipToLockEnabled = _security.flipToLockEnabled;
    _flipLockDelaySec = _security.flipLockDelaySec;
    _backupIntervalDays = _security.backupIntervalDays;
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    final v = await UpdateService.getCurrentVersionLabel();
    final list = await BackupService.listLocalBackups();
    if (mounted) {
      setState(() {
        _versionLabel = v;
        _localBackups = list;
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _titleCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _updateUrlCtrl.dispose();
    _ollamaCtrl.dispose();
    _syncCtrl.dispose();
    _cloudPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final email = _emailCtrl.text.trim();
    if (!SecurityService.isValidCorporateEmail(email)) {
      setState(() {
        _emailError = '僅允許崇瑋企業網域 (@swicovp.com, @swico.com.tw, @swico.com.cn)';
      });
      return;
    }

    await _security.saveProfile(
      name: _nameCtrl.text,
      title: _titleCtrl.text,
      phone: _phoneCtrl.text,
      email: email,
      plant: _selectedPlant,
      themeTemplate: _selectedTemplate,
      role: _selectedRole,
      lockEnabled: _lockEnabled,
      shakeToQrEnabled: _shakeToQrEnabled,
      shakeSensitivity: _shakeSensitivity,
      flipToLockEnabled: _flipToLockEnabled,
      flipLockDelaySec: _flipLockDelaySec,
      backupIntervalDays: _backupIntervalDays,
      updateManifestUrl: _updateUrlCtrl.text,
      ollamaEndpoint: _ollamaCtrl.text,
      syncEndpoint: _syncCtrl.text,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已更新崇瑋員工資訊、UI 模板與資安設定')),
    );
    widget.onProfileSaved?.call();
    if (Navigator.canPop(context)) Navigator.pop(context, true);
  }

  Future<String?> _askBackupPassword({required bool isRestore}) async {
    final ctrl = TextEditingController();
    final res = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isRestore ? '輸入備份還原密碼' : '設定備份保護密碼（選填）'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(
            labelText: isRestore ? '請輸入匯出時設定的密碼' : '留空則僅壓縮不加密',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(isRestore ? '解密還原' : '建立備份'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return res;
  }

  Future<void> _backupNow() async {
    final pwd = await _askBackupPassword(isRestore: false);
    if (pwd == null) return;
    setState(() => _busyBackup = true);
    try {
      await BackupService.exportAndShareBackup(password: pwd);
      await _loadInfo();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('備份失敗：$e')),
      );
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _restoreFromFilePicker() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.any);
      if (result == null || result.files.single.path == null) return;
      final path = result.files.single.path!;
      final file = File(path);
      if (!await BackupService.isValidBackupFile(file)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('這不是有效的 S-CARD 備份檔（支援 .scard / .json 或無副檔名備份）')),
        );
        return;
      }
      await _restoreFile(file);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('還原失敗：$e')),
      );
    }
  }

  Future<void> _restoreFile(File file) async {
    String? pwd;
    if (await BackupService.isEncryptedFile(file)) {
      if (!mounted) return;
      pwd = await _askBackupPassword(isRestore: true);
      if (pwd == null) return;
    }
    setState(() => _busyBackup = true);
    try {
      final res = await BackupService.restoreFromFile(file, password: pwd);
      if (!mounted) return;
      final imgMsg = res.imageErrors > 0 ? '，圖片異常 ${res.imageErrors} 張' : '，正反面與頭像皆已還原';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('還原完成：新增 ${res.restored} 張、略過重複 ${res.skipped} 張$imgMsg'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('還原失敗：$e')),
      );
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<String?> _ensureCloudAuthToken(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    final password = _cloudPasswordCtrl.text;
    if (password.isEmpty &&
        _security.cloudAuthToken.isNotEmpty &&
        _security.cloudAuthEmail == normalizedEmail) {
      return _security.cloudAuthToken;
    }
    if (password.length < 6) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('請輸入至少 6 碼登入密碼以進行雲端身分驗證')),
        );
      }
      return null;
    }
    final auth = await ScardCloudSync.authenticate(
      email: normalizedEmail,
      password: password,
    );
    await _security.setCloudAuth(email: auth.email, token: auth.token);
    _cloudPasswordCtrl.clear();
    return auth.token;
  }

  Future<void> _pushToCloud() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('請先填入「SWICO 企業信箱」作為雲端帳號')),
      );
      return;
    }
    setState(() => _busyCloudSync = true);
    try {
      final token = await _ensureCloudAuthToken(email);
      if (token == null) return;
      await ScardCloudSync.pushCurrentCards(email: email, authToken: token);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ 已成功推送最新名片與設定檔至雲端')),
      );
    } on CloudAuthUnauthorizedException catch (e) {
      await _security.clearCloudAuth();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('驗證失敗：$e')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('雲端推送失敗：$e')),
      );
    } finally {
      if (mounted) setState(() => _busyCloudSync = false);
    }
  }

  Future<void> _pullFromCloud() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('請先填入「SWICO 企業信箱」作為雲端帳號')),
      );
      return;
    }
    setState(() => _busyCloudSync = true);
    try {
      final token = await _ensureCloudAuthToken(email);
      if (token == null) return;
      final res = await ScardCloudSync.pullAndRestore(email: email, authToken: token);
      if (!mounted) return;
      if (res == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('雲端目前尚無此帳號的備份資料')),
        );
      } else {
        await _loadInfo();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ 雲端同步完成：新增 ${res.restored} 張、略過重複 ${res.skipped} 張'
              '${res.settingsRestored ? "，設定與個人名片已還原" : ""}',
            ),
          ),
        );
        widget.onProfileSaved?.call();
      }
    } on CloudAuthUnauthorizedException catch (e) {
      await _security.clearCloudAuth();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('驗證失敗：$e')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('雲端拉取失敗：$e')),
      );
    } finally {
      if (mounted) setState(() => _busyCloudSync = false);
    }
  }

  Widget _buildMotionSection() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.vibration, size: 18, color: Color(0xFF0D2B4E)),
                SizedBox(width: 6),
                Text(
                  '體感捷徑與防窺鎖定（Android / iOS 通用）',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('搖一搖開啟「我的 QR 名片」'),
              subtitle: const Text('僅於 App 前景偵測；已開啟 QR 時再搖一次返回'),
              value: _shakeToQrEnabled,
              onChanged: (v) => setState(() => _shakeToQrEnabled = v),
            ),
            if (_shakeToQrEnabled) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('觸發靈敏度', style: TextStyle(fontSize: 13)),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: SecurityService.shakeSensNormal,
                          label: Text('標準'),
                        ),
                        ButtonSegment(
                          value: SecurityService.shakeSensFirm,
                          label: Text('需較用力'),
                        ),
                      ],
                      selected: {_shakeSensitivity},
                      onSelectionChanged: (s) =>
                          setState(() => _shakeSensitivity = s.first),
                    ),
                  ],
                ),
              ),
            ],
            const Divider(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('手機翻面自動鎖定（防窺）'),
              subtitle: const Text('將螢幕朝下蓋於桌面，立即遮蔽名片並上鎖'),
              value: _flipToLockEnabled,
              onChanged: (v) => setState(() => _flipToLockEnabled = v),
            ),
            if (_flipToLockEnabled) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('蓋桌鎖定延遲', style: TextStyle(fontSize: 13)),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('立即鎖定')),
                        ButtonSegment(value: 2, label: Text('緩衝 2 秒')),
                      ],
                      selected: {_flipLockDelaySec},
                      onSelectionChanged: (s) =>
                          setState(() => _flipLockDelaySec = s.first),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lastBackup = _security.lastBackupAt;
    final lastText = lastBackup == null
        ? '尚未執行過備份'
        : '${lastBackup.year}-${lastBackup.month.toString().padLeft(2, '0')}-${lastBackup.day.toString().padLeft(2, '0')} '
            '${lastBackup.hour.toString().padLeft(2, '0')}:${lastBackup.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('SWICO 廠區、UI 模板與資安設定')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0D2B4E),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '崇瑋工業 SWICO · 數位製造文化',
                  style: TextStyle(
                    color: Color(0xFFF59E0B),
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '目前版本：$_versionLabel（支援 Android & iOS）\n'
                  '1. TWSW 台灣廠區 ｜ 2. VNSW 越南崇瑋 ｜ 3. VPSW 永福崇瑋',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade300),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '版本與自動更新狀態',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6EEF8),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$_versionLabel Release',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0D2B4E),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _updateUrlCtrl.text.trim().isEmpty
                        ? '狀態：預設已綁定 SWICO Google Drive 更新清單'
                        : '狀態：已自訂 Google Drive 自動檢查更新',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => UpdateService.checkForUpdate(context),
                      icon: const Icon(Icons.system_update_outlined),
                      label: const Text('檢查 / 下載更新'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '介面風格模板（可隨時切換）',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _selectedTemplate,
            decoration: const InputDecoration(
              labelText: '選擇 UI 視覺模板',
              prefixIcon: Icon(Icons.palette_outlined),
            ),
            items: const [
              DropdownMenuItem(
                value: SecurityService.templateNavy,
                child: Text('模板 A：SWICO 企業深海藍（旗艦標準）'),
              ),
              DropdownMenuItem(
                value: SecurityService.templateMinimal,
                child: Text('模板 B：極簡商務白（清單一鍵撥號／傳 LINE）'),
              ),
              DropdownMenuItem(
                value: SecurityService.templateDark,
                child: Text('模板 C：工業暗黑戰情版（護眼／省電）'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _selectedTemplate = v);
            },
          ),
          const Divider(height: 24),
          const Text(
            '個人資料（同步用於個人 QR 名片與防截圖浮水印）',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: '員工姓名'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(labelText: '職稱（選填）'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: '手機號碼（選填）'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'SWICO 企業信箱',
              hintText: 'name@swicovp.com',
              errorText: _emailError,
            ),
            onChanged: (_) {
              if (_emailError != null) setState(() => _emailError = null);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _cloudPasswordCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: '登入密碼（網頁與 App 共用驗證，至少 6 碼）',
              hintText: _security.hasCloudAuth ? '已通過驗證（留空可沿用目前憑證）' : '首次登入即設定此密碼',
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _selectedPlant,
            decoration: const InputDecoration(labelText: '所屬廠區'),
            items: BusinessCard.swicoPlants
                .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _selectedPlant = v);
            },
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            title: const Text('15 分鐘閒置自動鎖定 ＋ 生物辨識'),
            subtitle: const Text('支援指紋 / Face ID 解鎖'),
            value: _lockEnabled,
            onChanged: (v) => setState(() => _lockEnabled = v),
          ),
          const SizedBox(height: 8),
          _buildMotionSection(),
          const Divider(height: 24),
          const Text(
            '版本自動更新（Google Drive）',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _updateUrlCtrl,
            decoration: const InputDecoration(
              labelText: '自訂 Google Drive version.json 下載連結（選填）',
              hintText: '留空即自動使用崇瑋預設更新清單',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => UpdateService.checkForUpdate(context),
            icon: const Icon(Icons.system_update_outlined),
            label: const Text('檢查 Google Drive 新版本'),
          ),
          const Divider(height: 24),
          const Text(
            '內網 Ollama AI 精修（選配）',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ollamaCtrl,
            decoration: const InputDecoration(
              labelText: '工作站 Ollama 位址（例如 http://192.168.1.50:11434）',
            ),
          ),
          const Divider(height: 24),
          const Text(
            '團隊權限與中央同步設定',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _selectedRole,
            decoration: const InputDecoration(labelText: '人員權限角色'),
            items: const [
              DropdownMenuItem(
                value: SecurityService.roleMember,
                child: Text('一般成員（掃描與共用檢視）'),
              ),
              DropdownMenuItem(
                value: SecurityService.rolePlantLead,
                child: Text('廠區主管（可執行離職交接移轉）'),
              ),
              DropdownMenuItem(
                value: SecurityService.roleAdmin,
                child: Text('系統管理員（全廠管理與更新設定）'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _selectedRole = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _syncCtrl,
            decoration: const InputDecoration(
              labelText: '公司中央同步 API 位址（選填，預設使用加密封包協作）',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busyCloudSync ? null : _pushToCloud,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('立即推送到雲端'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busyCloudSync ? null : _pullFromCloud,
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('從雲端拉取'),
                ),
              ),
            ],
          ),
          if (_busyCloudSync) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          const Divider(height: 24),
          const Text(
            '週期備份與還原',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            value: _backupIntervalDays,
            decoration: const InputDecoration(labelText: '自動本機備份週期'),
            items: const [
              DropdownMenuItem(value: 0, child: Text('關閉自動備份')),
              DropdownMenuItem(value: 1, child: Text('每日自動備份')),
              DropdownMenuItem(value: 7, child: Text('每週自動備份（建議）')),
              DropdownMenuItem(value: 30, child: Text('每月自動備份')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _backupIntervalDays = v);
            },
          ),
          const SizedBox(height: 6),
          Text(
            '上次備份時間：$lastText',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busyBackup ? null : _backupNow,
                  icon: const Icon(Icons.backup_outlined),
                  label: const Text('立即備份並匯出'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busyBackup ? null : _restoreFromFilePicker,
                  icon: const Icon(Icons.restore_outlined),
                  label: const Text('從檔案還原'),
                ),
              ),
            ],
          ),
          if (_localBackups.isNotEmpty) ...[
            const SizedBox(height: 10),
            ..._localBackups.take(5).map((f) {
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.history),
                title: Text(p.basename(f.path), style: const TextStyle(fontSize: 13)),
                trailing: TextButton(
                  onPressed: _busyBackup ? null : () => _restoreFile(f),
                  child: const Text('還原'),
                ),
              );
            }),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _save,
            child: const Text('儲存並立即套用'),
          ),
        ],
      ),
    );
  }
}
