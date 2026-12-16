import 'package:adena_baby/features/home/yesterday_recap_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool show(int h, {int n = 5, bool done = false}) => YesterdayRecapCard.shouldShow(
      now: DateTime(2026, 12, 16, h, 30), yesterdayCount: n, done: done);

  test('yalnız sabah 06–12 arası', () {
    expect(show(3), isFalse); // gece beslenmesi
    expect(show(5), isFalse);
    expect(show(6), isTrue);
    expect(show(11), isTrue);
    expect(show(12), isFalse);
    expect(show(22), isFalse);
  });

  test('en az 3 kayıt', () {
    expect(show(8, n: 2), isFalse);
    expect(show(8, n: 3), isTrue);
  });

  test('o bebek için bugün açıldı/kapatıldıysa yok', () {
    expect(show(8, done: true), isFalse);
  });
}
