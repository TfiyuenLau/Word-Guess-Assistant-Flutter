import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../controllers/settings_controller.dart';
import '../../controllers/theme_controller.dart';

class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key});

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  late final TextEditingController _apiUrlController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _modelController;

  late final TextEditingController _signalingUrlController;
  late final TextEditingController _turnUrlController;
  late final TextEditingController _turnUsernameController;
  late final TextEditingController _turnCredentialController;

  bool _obscureApiKey = true;
  bool _obscureTurnCredential = true;
  bool _enableRelayFallback = P2pSettings.defaultEnableRelayFallback;
  bool _hasEdited = false;
  bool _hasEditedP2p = false;

  @override
  void initState() {
    super.initState();
    final current = ref.read(settingsControllerProvider);
    _apiUrlController = TextEditingController(text: current.apiUrl);
    _apiKeyController = TextEditingController(text: current.apiKey);
    _modelController = TextEditingController(text: current.model);

    final currentP2p = ref.read(p2pSettingsProvider);
    _signalingUrlController =
        TextEditingController(text: currentP2p.signalingUrl);
    _turnUrlController = TextEditingController(text: currentP2p.turnUrl);
    _turnUsernameController =
        TextEditingController(text: currentP2p.turnUsername);
    _turnCredentialController =
        TextEditingController(text: currentP2p.turnCredential);
    _enableRelayFallback = currentP2p.enableRelayFallback;
  }

  @override
  void dispose() {
    _apiUrlController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    _signalingUrlController.dispose();
    _turnUrlController.dispose();
    _turnUsernameController.dispose();
    _turnCredentialController.dispose();
    super.dispose();
  }

  void _syncControllers(LlmSettings settings) {
    if (_apiUrlController.text != settings.apiUrl) {
      _apiUrlController.text = settings.apiUrl;
    }
    if (_apiKeyController.text != settings.apiKey) {
      _apiKeyController.text = settings.apiKey;
    }
    if (_modelController.text != settings.model) {
      _modelController.text = settings.model;
    }
  }

  void _syncP2pControllers(P2pSettings settings) {
    if (_signalingUrlController.text != settings.signalingUrl) {
      _signalingUrlController.text = settings.signalingUrl;
    }
    if (_turnUrlController.text != settings.turnUrl) {
      _turnUrlController.text = settings.turnUrl;
    }
    if (_turnUsernameController.text != settings.turnUsername) {
      _turnUsernameController.text = settings.turnUsername;
    }
    if (_turnCredentialController.text != settings.turnCredential) {
      _turnCredentialController.text = settings.turnCredential;
    }
    if (_enableRelayFallback != settings.enableRelayFallback) {
      setState(() {
        _enableRelayFallback = settings.enableRelayFallback;
      });
    }
  }

  Future<void> _restoreDefaults() async {
    await ref.read(settingsControllerProvider.notifier).resetDefaults();
    await ref.read(p2pSettingsProvider.notifier).resetDefaults();
    if (!mounted) return;
    setState(() {
      _hasEdited = false;
      _hasEditedP2p = false;
      _apiUrlController.text = LlmSettings.defaultApiUrl;
      _apiKeyController.text = LlmSettings.defaultApiKey;
      _modelController.text = LlmSettings.defaultModel;
      _signalingUrlController.text = P2pSettings.defaultSignalingUrl;
      _turnUrlController.text = P2pSettings.defaultTurnUrl;
      _turnUsernameController.text = P2pSettings.defaultTurnUsername;
      _turnCredentialController.text = P2pSettings.defaultTurnCredential;
      _enableRelayFallback = P2pSettings.defaultEnableRelayFallback;
    });
  }

  Future<void> _saveSettings() async {
    final rawUrl = _apiUrlController.text.trim();
    final rawKey = _apiKeyController.text.trim();
    final rawModel = _modelController.text.trim();

    await ref.read(settingsControllerProvider.notifier).updateSettings(
          apiUrl: rawUrl.isEmpty ? LlmSettings.defaultApiUrl : rawUrl,
          apiKey: rawKey,
          model: rawModel.isEmpty ? LlmSettings.defaultModel : rawModel,
        );

    await ref.read(p2pSettingsProvider.notifier).updateSettings(
          signalingUrl: _signalingUrlController.text.trim(),
          turnUrl: _turnUrlController.text.trim(),
          turnUsername: _turnUsernameController.text.trim(),
          turnCredential: _turnCredentialController.text.trim(),
          enableRelayFallback: _enableRelayFallback,
        );

    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('设置已保存'),
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(themeControllerProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    ref.listen<LlmSettings>(settingsControllerProvider, (_, next) {
      if (!_hasEdited) {
        _syncControllers(next);
      }
    });

    ref.listen<P2pSettings>(p2pSettingsProvider, (_, next) {
      if (!_hasEditedP2p) {
        _syncP2pControllers(next);
      }
    });

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.settings_outlined,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '设置',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭',
                    icon: const Icon(Icons.close, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '主题',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kThemeOptions.map((opt) {
                  final isSelected = opt.type == currentTheme;
                  return InkWell(
                    onTap: () {
                      ref
                          .read(themeControllerProvider.notifier)
                          .setTheme(opt.type);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? theme.colorScheme.primaryContainer
                                .withValues(alpha: isDark ? 0.35 : 0.7)
                            : theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: isDark ? 0.4 : 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outlineVariant,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: opt.backgroundColor,
                              border: Border.all(
                                color: opt.primaryColor,
                                width: 2,
                              ),
                            ),
                            child: Center(
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: opt.primaryColor,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            opt.label,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: isSelected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                          if (isSelected) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.check,
                              size: 16,
                              color: theme.colorScheme.primary,
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(height: 1),
              ),
              Row(
                children: [
                  Text(
                    'AIGC 接口',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    triggerMode: TooltipTriggerMode.tap,
                    message:
                        '兼容 OpenAI Chat Completions 工具调用接口，默认 ChatAnywhere',
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.info_outline,
                        size: 17,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _apiUrlController,
                keyboardType: TextInputType.url,
                onChanged: (_) => _hasEdited = true,
                decoration: const InputDecoration(
                  labelText: 'API 地址',
                  hintText: 'https://api.chatanywhere.tech',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _apiKeyController,
                obscureText: _obscureApiKey,
                onChanged: (_) => _hasEdited = true,
                decoration: InputDecoration(
                  labelText: 'API Key',
                  hintText: 'sk-...',
                  isDense: true,
                  suffixIcon: IconButton(
                    tooltip: _obscureApiKey ? '显示' : '隐藏',
                    icon: Icon(
                      _obscureApiKey
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscureApiKey = !_obscureApiKey;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _modelController,
                onChanged: (_) => _hasEdited = true,
                decoration: const InputDecoration(
                  labelText: '模型名称',
                  hintText: LlmSettings.defaultModel,
                  isDense: true,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 14, bottom: 4),
                child: Divider(height: 1),
              ),
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: false,
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 8, bottom: 4),
                  visualDensity: VisualDensity.compact,
                  title: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '跨网联机（高级）',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        triggerMode: TooltipTriggerMode.tap,
                        message: '自定义信令与 STUN/TURN 中继，留空使用内置节点',
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.info_outline,
                            size: 17,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  children: [
                    TextField(
                      controller: _signalingUrlController,
                      keyboardType: TextInputType.url,
                      onChanged: (_) => _hasEditedP2p = true,
                      decoration: const InputDecoration(
                        labelText: '信令地址',
                        hintText: 'wss://...',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _turnUrlController,
                      keyboardType: TextInputType.url,
                      onChanged: (_) => _hasEditedP2p = true,
                      decoration: const InputDecoration(
                        labelText: 'STUN / TURN 地址',
                        hintText: 'turn:host:3478',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _turnUsernameController,
                      onChanged: (_) => _hasEditedP2p = true,
                      decoration: const InputDecoration(
                        labelText: 'TURN 用户名',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _turnCredentialController,
                      obscureText: _obscureTurnCredential,
                      onChanged: (_) => _hasEditedP2p = true,
                      decoration: InputDecoration(
                        labelText: 'TURN 凭证',
                        isDense: true,
                        suffixIcon: IconButton(
                          tooltip: _obscureTurnCredential ? '显示' : '隐藏',
                          icon: Icon(
                            _obscureTurnCredential
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscureTurnCredential = !_obscureTurnCredential;
                            });
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        '启用中继兜底',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      value: _enableRelayFallback,
                      onChanged: (value) {
                        setState(() {
                          _hasEditedP2p = true;
                          _enableRelayFallback = value;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 46),
                    ),
                    onPressed: _restoreDefaults,
                    child: const Text('恢复默认'),
                  ),
                  const Spacer(),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(104, 46),
                    ),
                    onPressed: _saveSettings,
                    child: const Text(
                      '保存',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
