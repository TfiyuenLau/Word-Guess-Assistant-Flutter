import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_guess_assistant_flutter/controllers/theme_controller.dart';
import 'package:word_guess_assistant_flutter/ui/widgets/avatar_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ThemeController & ThemeOptions Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('默认主题应为浅色 (light) 且 kThemeOptions 首位为浅色', () {
      final notifier = ThemeNotifier();
      expect(notifier.state, equals(AppThemeType.light));
      expect(kThemeOptions.length, equals(5));
      expect(kThemeOptions.first.type, equals(AppThemeType.light));
      expect(kThemeOptions.first.label, equals('浅色'));
      expect(kThemeOptions.first.isDark, isFalse);

      final lightTheme = notifier.getThemeData(AppThemeType.light);
      expect(lightTheme.brightness, equals(Brightness.light));
      expect(lightTheme.scaffoldBackgroundColor, equals(const Color(0xFFF8FAFC)));
      expect(lightTheme.appBarTheme.backgroundColor, equals(Colors.white));
    });

    test('切换全部可选主题及兼容主题并验证 ThemeData 正常生成', () async {
      final notifier = ThemeNotifier();

      for (final opt in kThemeOptions) {
        await notifier.setTheme(opt.type);
        expect(notifier.state, equals(opt.type));

        final themeData = notifier.getThemeData(opt.type);
        expect(themeData.useMaterial3, isTrue);
        expect(
          themeData.brightness,
          equals(opt.isDark ? Brightness.dark : Brightness.light),
        );
      }

      // 兼容旧版 crimson 主题不崩溃
      final crimsonTheme = notifier.getThemeData(AppThemeType.crimson);
      expect(crimsonTheme.brightness, equals(Brightness.dark));
    });

    test('主题设置持久化及未知值回退浅色校验', () async {
      final notifier = ThemeNotifier();
      await notifier.setTheme(AppThemeType.cyberpunk);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('wga_app_theme'), equals('cyberpunk'));

      // 模拟无效持久化值回退到 light
      SharedPreferences.setMockInitialValues({'wga_app_theme': 'unknown_legacy'});
      final fallbackNotifier = ThemeNotifier();
      await Future<void>.delayed(Duration.zero);
      expect(fallbackNotifier.state, equals(AppThemeType.light));
    });

    test('应用使用 NotoSansSC 及指定的中文字体回退顺序', () {
      expect(kAppFontFamily, 'NotoSansSC');
      expect(kAppFontFamilyFallback, [
        'NotoSansSC',
        'Microsoft YaHei UI',
        'Microsoft YaHei',
        'PingFang SC',
        'Hiragino Sans GB',
        'Noto Sans CJK SC',
        'Source Han Sans SC',
        'WenQuanYi Micro Hei',
        'SimHei',
        'sans-serif',
      ]);
    });

    for (final type in AppThemeType.values) {
      test('${type.name} 的常规及主色文字使用应用字体和回退列表', () {
        final notifier = ThemeNotifier();
        addTearDown(notifier.dispose);
        final theme = notifier.getThemeData(type);

        for (final textTheme in [theme.textTheme, theme.primaryTextTheme]) {
          for (final style in [
            textTheme.displayLarge!,
            textTheme.bodyMedium!,
            textTheme.labelSmall!,
          ]) {
            expect(style.fontFamily, kAppFontFamily);
            expect(style.fontFamilyFallback, kAppFontFamilyFallback);
          }
        }
      });
    }
  });

  group('Avatar System & SVG Normalization Tests', () {
    test('内置 18 个精品 SVG 头像与主 LOGO 完整性验证', () {
      expect(kBuiltinAvatars.length, equals(18));

      final characters = kBuiltinAvatars.where((a) => a.category == '特工角色');
      final animals = kBuiltinAvatars.where((a) => a.category == '萌系动物');
      final cyber = kBuiltinAvatars.where((a) => a.category == '赛博朋克');

      expect(characters.length, equals(6));
      expect(animals.length, equals(6));
      expect(cyber.length, equals(6));

      for (final item in kBuiltinAvatars) {
        final file = File(item.assetPath);
        expect(file.existsSync(), isTrue, reason: 'Missing ${item.assetPath}');
        final svg = file.readAsStringSync();
        expect(svg, contains('<svg'));
        expect(svg, isNot(contains('<text')));
      }

      final logoFile = File('assets/logo/app_logo.svg');
      expect(logoFile.existsSync(), isTrue);
      final logoSvg = logoFile.readAsStringSync();
      expect(logoSvg, contains('<svg'));
      expect(logoSvg, isNot(contains('<text')));
    });

    test('normalizeAvatarPath 兼容旧版及各种路径输入', () {
      expect(
        normalizeAvatarPath('/avatar/characters/detective.svg'),
        equals('assets/avatars/characters/detective.svg'),
      );
      expect(
        normalizeAvatarPath('avatar/cyber/agent.svg'),
        equals('assets/avatars/cyber/agent.svg'),
      );
      expect(
        normalizeAvatarPath('animals/cat.svg'),
        equals('assets/avatars/animals/cat.svg'),
      );
      expect(
        normalizeAvatarPath(''),
        equals('assets/avatars/characters/detective.svg'),
      );
    });
  });
}
