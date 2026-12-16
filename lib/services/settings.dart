import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Theme and language settings plus the loaded translation strings.
class Settings extends ChangeNotifier {
  Settings._();
  static final instance = Settings._();

  static const languages = {
    'en': 'English',
    'de': 'Deutsch',
    'tr': 'Türkçe',
    'es': 'Español',
    'fr': 'Français',
  };

  late SharedPreferences _prefs;
  ThemeMode themeMode = ThemeMode.system;

  /// The blurred cover of the current song shows through the glass (Spicetify-style).
  bool seeThrough = true;
  String language = 'en';
  Map<String, String> _strings = {};
  Map<String, String> _fallback = {};

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values[_prefs.getInt('theme') ?? ThemeMode.system.index];
    seeThrough = _prefs.getBool('seeThrough') ?? true;
    final system = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    language = _prefs.getString('lang') ?? (languages.containsKey(system) ? system : 'en');
    _fallback = await _read('en');
    _strings = await _read(language);
  }

  Future<Map<String, String>> _read(String lang) async =>
      (jsonDecode(await rootBundle.loadString('assets/i18n/$lang.json')) as Map)
          .cast<String, String>();

  Future<void> setTheme(ThemeMode mode) async {
    themeMode = mode;
    await _prefs.setInt('theme', mode.index);
    notifyListeners();
  }

  Future<void> setSeeThrough(bool on) async {
    seeThrough = on;
    await _prefs.setBool('seeThrough', on);
    notifyListeners();
  }

  Future<void> setLanguage(String lang) async {
    language = lang;
    _strings = await _read(lang);
    await _prefs.setString('lang', lang);
    notifyListeners();
  }

  /// Translates [key]; `{name}` placeholders are filled from [args].
  String t(String key, [Map<String, Object> args = const {}]) {
    var s = _strings[key] ?? _fallback[key] ?? key;
    args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }
}

String t(String key, [Map<String, Object> args = const {}]) =>
    Settings.instance.t(key, args);
