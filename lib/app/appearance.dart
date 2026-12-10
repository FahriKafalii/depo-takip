import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final appearanceProvider = NotifierProvider<Appearance, ThemeMode>(
  Appearance.new,
);

class Appearance extends Notifier<ThemeMode> {
  static const _channel = MethodChannel('com.depotakip.app/appearance');
  bool _changed = false;

  @override
  ThemeMode build() {
    if (Platform.isAndroid) unawaited(_load());
    return ThemeMode.dark;
  }

  Future<void> _load() async {
    try {
      final light = await _channel.invokeMethod<bool>('isLight');
      if (ref.mounted && !_changed && light == true) state = ThemeMode.light;
    } on PlatformException {
      // Dark is the default if Android cannot read its preference.
    }
  }

  Future<void> setLight(bool light) async {
    _changed = true;
    state = light ? ThemeMode.light : ThemeMode.dark;
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('setLight', light);
    }
  }
}
