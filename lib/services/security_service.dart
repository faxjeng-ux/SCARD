import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/business_card.dart';

class SecurityService extends ChangeNotifier {
  static final SecurityService instance = SecurityService._();
  SecurityService._();

  static const String templateNavy = 'navy'; // 模板 A：SWICO 企業深海藍
  static const String templateMinimal = 'minimal'; // 模板 B：極簡商務白（含快捷鈕）
  static const String templateDark = 'dark'; // 模板 C：工業暗黑戰情版

  static const String roleMember = 'member';
  static const String rolePlantLead = 'plant_lead';
  static const String roleAdmin = 'admin';

  static const String densityStandard = 'standard';
  static const String densityCompact = 'compact';
  static const String densityDense = 'dense';

  static const String shakeSensNormal = 'normal';
  static const String shakeSensFirm = 'firm';

  static const allowedDomains = [
    '@swicovp.com',
    '@swico.com.tw',
    '@swico.com.cn',
  ];

  static const String defaultDriveFolderUrl =
      'https://drive.google.com/drive/folders/1fX8v72W0vZuk-YSOu0hHqOA4ukIv34tT?usp=sharing';

  /// 管理員統一預設之 version.json 直接下載連結（填入後 50 位同仁免手動輸入）
  static const String defaultManifestUrl =
      'https://drive.google.com/uc?export=download&id=1EdQg44Er3EiddlpghLxwHX_8qtzACaGJ';

  static const Duration idleTimeout = Duration(minutes: 15);

  final LocalAuthentication _localAuth = LocalAuthentication();

  bool _isLocked = false;
  bool _privacyMaskEnabled = false;
  bool _lockEnabled = true;

  // v2.8.2：體感捷徑與翻面防窺鎖定（預設關閉）
  bool _shakeToQrEnabled = false;
  String _shakeSensitivity = shakeSensNormal;
  bool _flipToLockEnabled = false;
  int _flipLockDelaySec = 0;

  String _themeTemplate = templateNavy;
  String _cardDensity = densityStandard;
  String _role = roleMember;
  String _employeeName = 'SWICO 同仁';
  String _employeeTitle = '';
  String _employeePhone = '';
  String _employeeCompanyPhone = '';
  String _employeeDepartment = '';
  String _employeeNotes = '';
  String _employeeEmail = '';
  String _employeePlant = BusinessCard.swicoPlants.first;
  String _myCardImagePath = '';
  String _updateManifestUrl = '';
  String _ollamaEndpoint = '';
  String _syncEndpoint = '';
  String _cloudAuthToken = '';
  String _cloudAuthEmail = '';
  int _backupIntervalDays = 7;
  DateTime? _lastBackupAt;
  DateTime _lastActivity = DateTime.now();
  Timer? _idleTimer;

  bool get isLocked => _isLocked;
  bool get privacyMaskEnabled => _privacyMaskEnabled;
  bool get lockEnabled => _lockEnabled;
  bool get shakeToQrEnabled => _shakeToQrEnabled;
  String get shakeSensitivity => _shakeSensitivity;
  bool get flipToLockEnabled => _flipToLockEnabled;
  int get flipLockDelaySec => _flipLockDelaySec;
  String get themeTemplate => _themeTemplate;
  String get cardDensity => _cardDensity;
  String get role => _role;
  String get roleLabel {
    switch (_role) {
      case roleAdmin:
        return '系統管理員';
      case rolePlantLead:
        return '廠區主管';
      default:
        return '一般成員';
    }
  }

  bool get canManageHandover => _role == roleAdmin || _role == rolePlantLead;

  String get employeeName => _employeeName;
  String get employeeTitle => _employeeTitle;
  String get employeePhone => _employeePhone;
  String get employeeCompanyPhone => _employeeCompanyPhone;
  String get employeeDepartment => _employeeDepartment;
  String get employeeNotes => _employeeNotes;
  String get employeeEmail => _employeeEmail;
  String get employeePlant => _employeePlant;
  String get employeePlantCode => BusinessCard.extractPlantCode(_employeePlant);
  String get myCardImagePath => _myCardImagePath;
  String get updateManifestUrl => _updateManifestUrl;
  String get effectiveManifestUrl => _updateManifestUrl.trim().isNotEmpty
      ? _updateManifestUrl.trim()
      : defaultManifestUrl;
  String get ollamaEndpoint => _ollamaEndpoint;
  String get syncEndpoint => _syncEndpoint;
  String get cloudAuthToken => _cloudAuthToken;
  String get cloudAuthEmail => _cloudAuthEmail;
  bool get hasCloudAuth => _cloudAuthToken.isNotEmpty;
  int get backupIntervalDays => _backupIntervalDays;
  DateTime? get lastBackupAt => _lastBackupAt;

  String get watermarkText {
    final now = DateTime.now();
    final ts =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final idPart = _employeeEmail.isNotEmpty ? _employeeEmail : _employeeName;
    return 'SWICO 內部機密 · $employeePlantCode · $idPart · $ts';
  }

  BusinessCard buildMyPersonalCard() {
    return BusinessCard(
      scope: BusinessCard.scopeCompany,
      plantCode: employeePlantCode,
      department: _employeeDepartment,
      groupName: _employeePlant,
      name: _employeeName,
      title: _employeeTitle,
      company: '崇瑋工業股份有限公司 SWICO',
      mobile: _employeePhone,
      phone: _employeeCompanyPhone,
      email: _employeeEmail,
      notes: _employeeNotes,
      imagePath: _myCardImagePath,
    );
  }

  Future<void> init() async {
    await _loadSettings();
    _startIdleTimer();
  }

  Future<File> _settingsFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'scard_security.json'));
  }

  Future<void> _loadSettings() async {
    try {
      final file = await _settingsFile();
      if (await file.exists()) {
        final data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        _employeeName = (data['employeeName'] ?? 'SWICO 同仁') as String;
        _employeeTitle = (data['employeeTitle'] ?? '') as String;
        _employeePhone = (data['employeePhone'] ?? '') as String;
        _employeeCompanyPhone = (data['employeeCompanyPhone'] ?? '') as String;
        _employeeDepartment = (data['employeeDepartment'] ?? '') as String;
        _employeeNotes = (data['employeeNotes'] ?? '') as String;
        final dens = (data['cardDensity'] ?? densityStandard) as String;
        if ([densityStandard, densityCompact, densityDense].contains(dens)) {
          _cardDensity = dens;
        }
        _employeeEmail = (data['employeeEmail'] ?? '') as String;
        final plant = (data['employeePlant'] ?? '') as String;
        if (BusinessCard.swicoPlants.contains(plant)) _employeePlant = plant;
        final tpl = (data['themeTemplate'] ?? templateNavy) as String;
        if ([templateNavy, templateMinimal, templateDark].contains(tpl)) {
          _themeTemplate = tpl;
        }
        final savedRole = (data['role'] ?? roleMember) as String;
        if ([roleMember, rolePlantLead, roleAdmin].contains(savedRole)) {
          _role = savedRole;
        }
        _myCardImagePath = (data['myCardImagePath'] ?? '') as String;
        _lockEnabled = (data['lockEnabled'] ?? true) as bool;
        _shakeToQrEnabled = (data['shakeToQrEnabled'] ?? false) as bool;
        final sens = (data['shakeSensitivity'] ?? shakeSensNormal) as String;
        if ([shakeSensNormal, shakeSensFirm].contains(sens)) {
          _shakeSensitivity = sens;
        }
        _flipToLockEnabled = (data['flipToLockEnabled'] ?? false) as bool;
        final delay = (data['flipLockDelaySec'] ?? 0) as int;
        _flipLockDelaySec = delay == 2 ? 2 : 0;
        _updateManifestUrl = (data['updateManifestUrl'] ?? '') as String;
        _ollamaEndpoint = (data['ollamaEndpoint'] ?? '') as String;
        _syncEndpoint = (data['syncEndpoint'] ?? '') as String;
        _cloudAuthToken = (data['cloudAuthToken'] ?? '') as String;
        _cloudAuthEmail = (data['cloudAuthEmail'] ?? '') as String;
        _backupIntervalDays = (data['backupIntervalDays'] ?? 7) as int;
        final lastStr = data['lastBackupAt'] as String?;
        if (lastStr != null) _lastBackupAt = DateTime.tryParse(lastStr);
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    final file = await _settingsFile();
    await file.writeAsString(jsonEncode({
      'employeeName': _employeeName,
      'employeeTitle': _employeeTitle,
      'employeePhone': _employeePhone,
      'employeeCompanyPhone': _employeeCompanyPhone,
      'employeeDepartment': _employeeDepartment,
      'employeeNotes': _employeeNotes,
      'cardDensity': _cardDensity,
      'employeeEmail': _employeeEmail,
      'employeePlant': _employeePlant,
      'themeTemplate': _themeTemplate,
      'role': _role,
      'myCardImagePath': _myCardImagePath,
      'lockEnabled': _lockEnabled,
      'shakeToQrEnabled': _shakeToQrEnabled,
      'shakeSensitivity': _shakeSensitivity,
      'flipToLockEnabled': _flipToLockEnabled,
      'flipLockDelaySec': _flipLockDelaySec,
      'updateManifestUrl': _updateManifestUrl,
      'ollamaEndpoint': _ollamaEndpoint,
      'syncEndpoint': _syncEndpoint,
      'cloudAuthToken': _cloudAuthToken,
      'cloudAuthEmail': _cloudAuthEmail,
      'backupIntervalDays': _backupIntervalDays,
      'lastBackupAt': _lastBackupAt?.toIso8601String(),
    }));
  }

  Future<void> setCloudAuth({
    required String email,
    required String token,
  }) async {
    _cloudAuthEmail = email.trim().toLowerCase();
    _cloudAuthToken = token;
    await _persist();
    notifyListeners();
  }

  Future<void> clearCloudAuth() async {
    _cloudAuthToken = '';
    _cloudAuthEmail = '';
    await _persist();
    notifyListeners();
  }

  Future<void> saveMyCardImage(String path) async {
    _myCardImagePath = path;
    await _persist();
    notifyListeners();
  }

  Future<void> setCardDensity(String density) async {
    if (![densityStandard, densityCompact, densityDense].contains(density)) return;
    _cardDensity = density;
    await _persist();
    notifyListeners();
  }

  Future<void> updateMyCardProfile({
    required String name,
    required String title,
    required String department,
    required String mobile,
    required String companyPhone,
    required String email,
    required String plant,
    required String notes,
  }) async {
    _employeeName = name.trim().isEmpty ? 'SWICO 同仁' : name.trim();
    _employeeTitle = title.trim();
    _employeeDepartment = department.trim();
    _employeePhone = mobile.trim();
    _employeeCompanyPhone = companyPhone.trim();
    _employeeEmail = email.trim().toLowerCase();
    _employeePlant = plant;
    _employeeNotes = notes.trim();
    await _persist();
    notifyListeners();
  }

  Future<void> saveProfile({
    required String name,
    required String title,
    required String phone,
    required String email,
    required String plant,
    required String themeTemplate,
    required String role,
    required bool lockEnabled,
    required bool shakeToQrEnabled,
    required String shakeSensitivity,
    required bool flipToLockEnabled,
    required int flipLockDelaySec,
    required int backupIntervalDays,
    required String updateManifestUrl,
    required String ollamaEndpoint,
    required String syncEndpoint,
  }) async {
    _employeeName = name.trim().isEmpty ? 'SWICO 同仁' : name.trim();
    _employeeTitle = title.trim();
    _employeePhone = phone.trim();
    _employeeEmail = email.trim().toLowerCase();
    _employeePlant = plant;
    _themeTemplate = themeTemplate;
    _role = role;
    _lockEnabled = lockEnabled;
    _shakeToQrEnabled = shakeToQrEnabled;
    _shakeSensitivity =
        [shakeSensNormal, shakeSensFirm].contains(shakeSensitivity)
            ? shakeSensitivity
            : shakeSensNormal;
    _flipToLockEnabled = flipToLockEnabled;
    _flipLockDelaySec = flipLockDelaySec == 2 ? 2 : 0;
    _backupIntervalDays = backupIntervalDays;
    _updateManifestUrl = updateManifestUrl.trim();
    _ollamaEndpoint = ollamaEndpoint.trim();
    _syncEndpoint = syncEndpoint.trim();
    await _persist();
    notifyListeners();
  }

  Future<void> markBackupCompleted() async {
    _lastBackupAt = DateTime.now();
    await _persist();
    notifyListeners();
  }

  static bool isValidCorporateEmail(String email) {
    final trimmed = email.trim().toLowerCase();
    if (trimmed.isEmpty) return true;
    return allowedDomains.any((domain) => trimmed.endsWith(domain));
  }

  void togglePrivacyMask() {
    _privacyMaskEnabled = !_privacyMaskEnabled;
    notifyListeners();
  }

  void recordActivity() {
    _lastActivity = DateTime.now();
  }

  void checkIdleTimeout() {
    if (!_lockEnabled) return;
    if (DateTime.now().difference(_lastActivity) >= idleTimeout) {
      lockNow();
    }
  }

  void lockNow({bool force = false}) {
    if (!_lockEnabled && !force) return;
    if (_isLocked) return;
    _isLocked = true;
    notifyListeners();
  }

  Future<bool> authenticateAndUnlock() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      if (!canCheck && !isSupported) {
        _isLocked = false;
        recordActivity();
        notifyListeners();
        return true;
      }

      final didAuth = await _localAuth.authenticate(
        localizedReason: '請驗證生物辨識或裝置密碼以解鎖 S-CARD 企業名片庫',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
      if (didAuth) {
        _isLocked = false;
        recordActivity();
        notifyListeners();
      }
      return didAuth;
    } catch (_) {
      return false;
    }
  }

  void _startIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      checkIdleTimeout();
    });
  }
}
