import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/ad_widgets.dart';
import '../../core/api_error.dart';
import '../../core/config.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/health_repository.dart';
import '../../data/sync_gate.dart';
import '../../models/vaccine.dart';
import '../babies/baby_controller.dart';

/// Android aşı takvimi — sunucu sayfası (`/web/vaccines`) WebView'da.
///
/// Sayfa yalnız görünümdür; aşı listesi uygulamanın YEREL verisinden
/// `window.adenaRender(...)` ile verilir, "Yapıldı/Geri al" dokunuşları
/// `AdenaBridge` kanalıyla geri gelir ve yerel kayda yazılır (premium'da mevcut
/// sağlık senkronu sunucuya taşır). Ücretsiz/misafir kullanıcıda da çalışır.
/// Yalnız sunucu ayarı `android_full_features` açıkken ulaşılır.
class VaccinesWebScreen extends ConsumerStatefulWidget {
  const VaccinesWebScreen({super.key});

  @override
  ConsumerState<VaccinesWebScreen> createState() => _VaccinesWebScreenState();
}

class _VaccinesWebScreenState extends ConsumerState<VaccinesWebScreen> {
  late final WebViewController _web;
  bool _ready = false; // sayfa köprüyü kurdu ("ready" mesajı geldi)
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel('AdenaBridge', onMessageReceived: _onMessage)
      ..setNavigationDelegate(NavigationDelegate(
        // Yalnız kendi sayfamız; başka adrese gezinme yok.
        onNavigationRequest: (req) =>
            req.url.startsWith(_pageBase) ? NavigationDecision.navigate : NavigationDecision.prevent,
        onWebResourceError: (err) {
          if (err.isForMainFrame ?? true) setState(() => _failed = true);
        },
      ));
    _load();
  }

  static String get _pageBase => '${AppConfig.apiBaseUrl}/web/vaccines';

  void _load() {
    setState(() {
      _failed = false;
      _ready = false;
    });
    _web.loadRequest(Uri.parse(
        '$_pageBase?lang=${Uri.encodeQueryComponent(I18n.instance.locale)}'));
  }

  Future<void> _onMessage(JavaScriptMessage m) async {
    final baby = ref.read(activeBabyProvider);
    if (baby == null) return;
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(m.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (msg['action']) {
      case 'ready':
        _ready = true;
        await _push();
      case 'done' || 'undo':
        if (!ref.read(canFullWriteProvider(baby.id))) return;
        final key = msg['key'] as String?;
        if (key == null) return;
        final done = msg['action'] == 'done';
        final date = done ? DateTime.tryParse('${msg['date']}') : null;
        try {
          await ref
              .read(healthRepositoryProvider)
              .setVaccineDone(baby.id, key, done: done, date: date);
          ref.invalidate(vaccinesProvider(baby.id));
          if (mounted) showAdToast(context, done ? tr('Kaydedildi') : tr('Geri alındı'));
        } catch (e) {
          if (mounted) showAdError(context, apiErrorText(e));
        }
        await _push();
    }
  }

  String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Yerel aşı listesini sayfaya ver.
  Future<void> _push() async {
    if (!_ready || !mounted) return;
    final baby = ref.read(activeBabyProvider);
    if (baby == null) return;
    final List<Vaccine> list;
    try {
      list = await ref.read(vaccinesProvider(baby.id).future);
    } catch (_) {
      return;
    }
    final sorted = [...list]..sort((a, b) {
        final c = a.months.compareTo(b.months);
        return c != 0 ? c : a.dueDate.compareTo(b.dueDate);
      });
    final payload = {
      'today': _iso(DateTime.now()),
      'canWrite': ref.read(canFullWriteProvider(baby.id)),
      'dark': AppColors.brightness == Brightness.dark,
      'vaccines': [
        for (final v in sorted)
          {
            'key': v.key,
            'name': v.name,
            'due': _iso(v.dueDate),
            'done': v.done,
            'doneDate': v.doneDate == null ? null : _iso(v.doneDate!),
            'months': v.months,
            'optional': v.optional,
          }
      ],
    };
    // jsonEncode çıktısı geçerli bir JS ifadesidir (string/escape güvenli).
    await _web.runJavaScript('window.adenaRender(${jsonEncode(payload)});');
  }

  @override
  Widget build(BuildContext context) {
    final baby = ref.watch(activeBabyProvider);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Aşı Takvimi')),
            if (baby != null)
              Text(baby.name,
                  style: TextStyle(
                      fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      body: _failed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.wifi_off_rounded, size: 40, color: AppColors.muted),
                    const SizedBox(height: 12),
                    Text(tr('Aşı takvimini açmak için internet bağlantısı gerekiyor.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _load, child: Text(tr('Tekrar dene'))),
                  ],
                ),
              ),
            )
          : WebViewWidget(controller: _web),
    );
  }
}
