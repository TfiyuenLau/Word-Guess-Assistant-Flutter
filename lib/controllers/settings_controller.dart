import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// AIGC 大模型接口配置模型
class LlmSettings {
  static const String defaultApiUrl =
      'https://api.chatanywhere.tech/v1/chat/completions';
  static const String defaultModel = 'deepseek-v4.1-flash-1017';
  static const String defaultApiKey = '';

  final String apiUrl;
  final String apiKey;
  final String model;

  const LlmSettings({
    this.apiUrl = defaultApiUrl,
    this.apiKey = defaultApiKey,
    this.model = defaultModel,
  });

  bool get isConfigured =>
      apiUrl.trim().isNotEmpty &&
      apiKey.trim().isNotEmpty &&
      model.trim().isNotEmpty;

  /// 自动补全兼容 OpenAI Chat Completions 端点路径
  String get resolvedEndpoint {
    var trimmed = apiUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.isEmpty) return '';
    if (trimmed.endsWith('/chat/completions')) {
      return trimmed;
    }
    if (trimmed.endsWith('/v1')) {
      return '$trimmed/chat/completions';
    }
    return '$trimmed/v1/chat/completions';
  }

  LlmSettings copyWith({
    String? apiUrl,
    String? apiKey,
    String? model,
  }) {
    return LlmSettings(
      apiUrl: apiUrl ?? this.apiUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LlmSettings &&
        other.apiUrl == apiUrl &&
        other.apiKey == apiKey &&
        other.model == model;
  }

  @override
  int get hashCode => Object.hash(apiUrl, apiKey, model);
}

/// 全局 AIGC 设置持久化控制器
class SettingsController extends StateNotifier<LlmSettings> {
  static const String prefKeyApiUrl = 'wga_llm_api_url';
  static const String prefKeyApiKey = 'wga_llm_api_key';
  static const String prefKeyModel = 'wga_llm_model';

  bool _dirty = false;

  SettingsController() : super(const LlmSettings()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _dirty) return;

      final savedUrl = prefs.getString(prefKeyApiUrl);
      final savedKey = prefs.getString(prefKeyApiKey);
      final savedModel = prefs.getString(prefKeyModel);

      state = LlmSettings(
        apiUrl: (savedUrl != null && savedUrl.trim().isNotEmpty)
            ? savedUrl.trim()
            : LlmSettings.defaultApiUrl,
        apiKey: savedKey?.trim() ?? LlmSettings.defaultApiKey,
        model: (savedModel != null && savedModel.trim().isNotEmpty)
            ? savedModel.trim()
            : LlmSettings.defaultModel,
      );
    } catch (_) {}
  }

  Future<void> updateSettings({
    String? apiUrl,
    String? apiKey,
    String? model,
  }) async {
    _dirty = true;
    final next = state.copyWith(
      apiUrl: apiUrl?.trim(),
      apiKey: apiKey?.trim(),
      model: model?.trim(),
    );
    state = next;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKeyApiUrl, next.apiUrl);
      await prefs.setString(prefKeyApiKey, next.apiKey);
      await prefs.setString(prefKeyModel, next.model);
    } catch (_) {}
  }

  Future<void> resetDefaults() async {
    _dirty = true;
    const next = LlmSettings();
    state = next;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKeyApiUrl, next.apiUrl);
      await prefs.setString(prefKeyApiKey, next.apiKey);
      await prefs.setString(prefKeyModel, next.model);
    } catch (_) {}
  }
}

final settingsControllerProvider =
    StateNotifierProvider<SettingsController, LlmSettings>((ref) {
  return SettingsController();
});

/// 跨局域网 WebRTC P2P 联机配置模型
class P2pSettings {
  static const String defaultSignalingUrl = '';
  static const String defaultTurnUrl = '';
  static const String defaultTurnUsername = '';
  static const String defaultTurnCredential = '';
  static const bool defaultEnableRelayFallback = true;

  final String signalingUrl;
  final String turnUrl;
  final String turnUsername;
  final String turnCredential;
  final bool enableRelayFallback;

  const P2pSettings({
    this.signalingUrl = defaultSignalingUrl,
    this.turnUrl = defaultTurnUrl,
    this.turnUsername = defaultTurnUsername,
    this.turnCredential = defaultTurnCredential,
    this.enableRelayFallback = defaultEnableRelayFallback,
  });

  bool get hasCustomSignaling => signalingUrl.trim().isNotEmpty;
  bool get hasCustomTurn => turnUrl.trim().isNotEmpty;

  /// 将用户填写的自定义 STUN/TURN 地址组装为 flutter_webrtc iceServers 列表
  List<Map<String, dynamic>> buildCustomIceServers() {
    final raw = turnUrl.trim();
    if (raw.isEmpty) return const [];
    final urls = raw
        .split(RegExp(r'[\s,;]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (urls.isEmpty) return const [];

    final user = turnUsername.trim();
    final cred = turnCredential.trim();
    return urls.map((u) {
      final entry = <String, dynamic>{'urls': u};
      if (user.isNotEmpty) {
        entry['username'] = user;
      }
      if (cred.isNotEmpty) {
        entry['credential'] = cred;
      }
      return entry;
    }).toList();
  }

  P2pSettings copyWith({
    String? signalingUrl,
    String? turnUrl,
    String? turnUsername,
    String? turnCredential,
    bool? enableRelayFallback,
  }) {
    return P2pSettings(
      signalingUrl: signalingUrl ?? this.signalingUrl,
      turnUrl: turnUrl ?? this.turnUrl,
      turnUsername: turnUsername ?? this.turnUsername,
      turnCredential: turnCredential ?? this.turnCredential,
      enableRelayFallback: enableRelayFallback ?? this.enableRelayFallback,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is P2pSettings &&
        other.signalingUrl == signalingUrl &&
        other.turnUrl == turnUrl &&
        other.turnUsername == turnUsername &&
        other.turnCredential == turnCredential &&
        other.enableRelayFallback == enableRelayFallback;
  }

  @override
  int get hashCode => Object.hash(
        signalingUrl,
        turnUrl,
        turnUsername,
        turnCredential,
        enableRelayFallback,
      );
}

/// 跨局域网 P2P 联机设置持久化控制器
class P2pSettingsController extends StateNotifier<P2pSettings> {
  static const String prefKeySignalingUrl = 'wga_p2p_signaling_url';
  static const String prefKeyTurnUrl = 'wga_p2p_turn_url';
  static const String prefKeyTurnUsername = 'wga_p2p_turn_username';
  static const String prefKeyTurnCredential = 'wga_p2p_turn_credential';
  static const String prefKeyRelayFallback = 'wga_p2p_relay_fallback';

  bool _dirty = false;

  P2pSettingsController() : super(const P2pSettings()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _dirty) return;

      state = P2pSettings(
        signalingUrl: prefs.getString(prefKeySignalingUrl)?.trim() ??
            P2pSettings.defaultSignalingUrl,
        turnUrl: prefs.getString(prefKeyTurnUrl)?.trim() ??
            P2pSettings.defaultTurnUrl,
        turnUsername: prefs.getString(prefKeyTurnUsername)?.trim() ??
            P2pSettings.defaultTurnUsername,
        turnCredential: prefs.getString(prefKeyTurnCredential)?.trim() ??
            P2pSettings.defaultTurnCredential,
        enableRelayFallback: prefs.getBool(prefKeyRelayFallback) ??
            P2pSettings.defaultEnableRelayFallback,
      );
    } catch (_) {}
  }

  Future<void> updateSettings({
    String? signalingUrl,
    String? turnUrl,
    String? turnUsername,
    String? turnCredential,
    bool? enableRelayFallback,
  }) async {
    _dirty = true;
    final next = state.copyWith(
      signalingUrl: signalingUrl?.trim(),
      turnUrl: turnUrl?.trim(),
      turnUsername: turnUsername?.trim(),
      turnCredential: turnCredential?.trim(),
      enableRelayFallback: enableRelayFallback,
    );
    state = next;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKeySignalingUrl, next.signalingUrl);
      await prefs.setString(prefKeyTurnUrl, next.turnUrl);
      await prefs.setString(prefKeyTurnUsername, next.turnUsername);
      await prefs.setString(prefKeyTurnCredential, next.turnCredential);
      await prefs.setBool(prefKeyRelayFallback, next.enableRelayFallback);
    } catch (_) {}
  }

  Future<void> resetDefaults() async {
    _dirty = true;
    const next = P2pSettings();
    state = next;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefKeySignalingUrl, next.signalingUrl);
      await prefs.setString(prefKeyTurnUrl, next.turnUrl);
      await prefs.setString(prefKeyTurnUsername, next.turnUsername);
      await prefs.setString(prefKeyTurnCredential, next.turnCredential);
      await prefs.setBool(prefKeyRelayFallback, next.enableRelayFallback);
    } catch (_) {}
  }
}

final p2pSettingsProvider =
    StateNotifierProvider<P2pSettingsController, P2pSettings>((ref) {
  return P2pSettingsController();
});
