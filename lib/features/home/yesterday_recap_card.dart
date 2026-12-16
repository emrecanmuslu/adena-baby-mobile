import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/adena_icons.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/home_nudge_prefs.dart';
import '../../models/baby.dart';
import '../records/record_controller.dart';
import 'yesterday_recap_sheet.dart';

/// "Dün nasıl geçti?" — ana sayfanın üstünde KAPATILABİLİR kart (eskiden
/// açılışta kendiliğinden açılan modal'dı; gece beslenmesinde/bildirimden
/// hızlı kayıtta kullanıcının önünü kesiyordu).
///
/// Kurallar:
/// - Yalnız sabah [startHour]–[endHour) arası (gece açılışlarında hiç yok).
/// - Dün en az [minRecords] kayıt olmalı (zayıf özet için yer kaplamasın).
/// - BEBEK BAŞINA günde bir: kartı açan ya da X ile kapatan o bebek için o gün
///   bir daha görmez; diğer bebeğe geçince onun kartı (varsa) görünür.
/// - Özet yalnız karta dokununca açılır — hiçbir zaman kendiliğinden değil.
class YesterdayRecapCard extends ConsumerStatefulWidget {
  final Baby baby;
  const YesterdayRecapCard({super.key, required this.baby});

  static const startHour = 6;
  static const endHour = 12;
  static const minRecords = 3;

  /// Saf görünürlük kuralı (test edilebilir).
  static bool shouldShow(
          {required DateTime now, required int yesterdayCount, required bool done}) =>
      !done &&
      now.hour >= startHour &&
      now.hour < endHour &&
      yesterdayCount >= minRecords;

  @override
  ConsumerState<YesterdayRecapCard> createState() => _YesterdayRecapCardState();
}

class _YesterdayRecapCardState extends ConsumerState<YesterdayRecapCard> {
  // null = tercih okunuyor (flaş olmasın diye gizli).
  bool? _done;
  bool _opening = false;

  String get _prefId => 'yesterday_${widget.baby.id}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant YesterdayRecapCard old) {
    super.didUpdateWidget(old);
    if (old.baby.id != widget.baby.id) {
      _done = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.baby.id;
    final shown = await HomeNudgePrefs.instance.shownToday(_prefId);
    if (!mounted || id != widget.baby.id) return;
    setState(() => _done = shown);
  }

  Future<void> _dismiss() async {
    setState(() => _done = true);
    await HomeNudgePrefs.instance.markShownToday(_prefId);
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      final baby = widget.baby;
      final bundle = await loadYesterdayRecap(ref, baby);
      if (!mounted) return;
      if (bundle == null) {
        await _dismiss();
        return;
      }
      await _dismiss();
      if (!mounted) return;
      await showYesterdayRecap(context, ref, baby, bundle);
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final baby = widget.baby;
    if (baby.isExpecting || _done != false) return const SizedBox.shrink();
    final now = DateTime.now();
    final yesterday =
        DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
    final count = ref
            .watch(dayRecordsProvider((babyId: baby.id, day: yesterday)))
            .asData
            ?.value
            .length ??
        0;
    if (!YesterdayRecapCard.shouldShow(
        now: now, yesterdayCount: count, done: false)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _open,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.coral.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: AppColors.coral.withValues(alpha: 0.35), width: 1),
            ),
            child: Row(
              children: [
                const AdenaIcon('sunrise', size: 22, color: AppColors.coral),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Dünün özeti hazır'),
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                            color: AppColors.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        trp('{baby} için dün {n} kayıt · görmek için dokun',
                            {'baby': baby.name, 'n': count}),
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('Kapat'),
                  icon: Icon(Icons.close_rounded,
                      size: 18, color: AppColors.muted),
                  onPressed: _dismiss,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
