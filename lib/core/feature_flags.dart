import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

/// Sunucu ayarları (`GET /app-config`). Yalnız Android Play derlemesinde
/// ([kPlayLite]) anlamlıdır; iOS hep tam özellikli.
///
/// `android_full_features`:
///  - kapalı → Android "lite" görünüm (sağlık özellikleri gizli),
///  - açık   → kalıcı çıkarılanlar dışında her şey görünür (aşı takvimi WebView).
///
/// Değer açılışta önbellekten okunur ve o oturum boyunca SABİTTİR (router, sorgu
/// filtreleri, bildirimler tutarlı kalsın). Sunucudan gelen yeni değer kaydedilir
/// ve bir sonraki soğuk açılışta uygulanır. Önbellek hiç yoksa (ilk kurulum)
/// sunucu en fazla 2 sn beklenir; cevap gelmezse güvenli varsayılan = lite.
class FeatureFlags {
  FeatureFlags._();

  static const _key = 'ff_android_full_features';
  static bool _androidFull = false;

  /// Bu oturumda Android tam özellik açık mı?
  static bool get androidFull => _androidFull;

  @visibleForTesting
  static set androidFullForTest(bool v) => _androidFull = v;

  /// main(): runApp öncesi çağrılır (API adresi ayarlandıktan sonra).
  static Future<void> load() async {
    if (!kPlayLite) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getBool(_key);
      if (cached != null) {
        _androidFull = cached;
        unawaited(_refresh(prefs)); // bir sonraki açılış için tazele
        return;
      }
      final fresh = await _fetch().timeout(const Duration(seconds: 2),
          onTimeout: () => null);
      if (fresh != null) {
        _androidFull = fresh;
        await prefs.setBool(_key, fresh);
      } else {
        unawaited(_refresh(prefs));
      }
    } catch (_) {
      // Önbellek/ağ hatası → güvenli varsayılan (lite).
    }
  }

  /// Arka plan isolate'i (push işleyicisi) için: kayıtlı son değer.
  static Future<bool> storedAndroidFull() async {
    if (!kPlayLite) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _refresh(SharedPreferences prefs) async {
    final v = await _fetch();
    if (v != null) await prefs.setBool(_key, v);
  }

  static Future<bool?> _fetch() async {
    try {
      final dio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4)));
      final r = await dio.get('${AppConfig.apiBaseUrl}/app-config');
      final v = (r.data is Map) ? r.data['android_full_features'] : null;
      return v is bool ? v : null;
    } catch (_) {
      return null;
    }
  }
}

/// Sağlık özellikleri bu oturumda gizli mi? (Android Play derlemesi + sunucu
/// ayarı kapalı). iOS'ta ve testlerde hep false.
///
/// Kalıcı çıkarılanlar (belirti bakım rehberi, "112'yi ara" uyarıları) ve aşı
/// takviminin yerel ekranları bunu DEĞİL doğrudan derleme sabiti [kPlayLite]'ı
/// kullanır → Android paketine hiç girmez.
bool get liteActive => kPlayLite && !FeatureFlags.androidFull;
