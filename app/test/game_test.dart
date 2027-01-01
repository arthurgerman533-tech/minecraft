import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:paxvanila/game/game.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 16, 12); // 17:00 по Алматы

  test('день по Алматы и код дня как в paxappcode.sk', () {
    expect(
      dayKey(DateTime.utc(2026, 12, 16, 18, 59)),
      dayKey(DateTime.utc(2026, 12, 16, 0)),
    );
    expect(
      dayKey(DateTime.utc(2026, 12, 16, 19)),
      dayKey(DateTime.utc(2026, 12, 16, 18)) + 1,
    ); // 00:00 Алматы
    expect(appCode(' Arthur ', 20438), 'BA0CF5');
  });

  test('доход копится офлайн до предела склада', () {
    final s = GameState()..tick(t0, rnd: Random(1));
    s.tick(t0.add(const Duration(hours: 2)), rnd: Random(1));
    expect(s.stockOf(Res.gold), 40); // рудник 1: 20 в час
    s.tick(t0.add(const Duration(hours: 30)), rnd: Random(99));
    expect(s.stockOf(Res.gold) <= 20 * capHours(0), true);
    final before = s.gold;
    final (g, _, _) = s.collect(t0.add(const Duration(hours: 30)));
    expect(s.gold, before + g);
    expect(s.stockOf(Res.gold), 0);
  });

  test('улучшение со строителем и таймером', () {
    final s = GameState()..tick(t0, rnd: Random(1));
    s.gold = 1000;
    s.wood = 1000;
    expect(s.whyNot('farm'), '');
    expect(s.upgrade('farm', t0), true);
    expect(s.whyNot('mill'), 'строители заняты');
    expect(s.level('farm'), 0);
    s.tick(t0.add(const Duration(minutes: 2)), rnd: Random(1));
    expect(s.level('farm'), 1);
    expect(s.whyNot('farm'), 'нужна Ратуша 2');
  });

  test('миссии, бонус за вход и код только после всех трёх', () {
    final s = GameState()..tick(t0, rnd: Random(3));
    s.nick = 'Arthur';
    expect(s.todays.length, 3);
    expect(s.serverCode(), null);
    for (final id in s.todays) {
      s.progress(id, missionById(id).goal);
    }
    expect(s.allDone, true);
    expect(s.serverCode(), appCode('Arthur', s.day));
    final b = s.claimBonus();
    expect(b, dailyBonus[0]);
    expect(s.claimBonus(), null);
    // завтра серия растёт, через день сбрасывается
    s.tick(t0.add(const Duration(days: 1)), rnd: Random(3));
    expect(s.bonusStep, 2);
    s.tick(t0.add(const Duration(days: 3)), rnd: Random(3));
    expect(s.bonusStep, 1);
  });

  test('набег и сохранение', () {
    final s = GameState()..tick(t0, rnd: Random(5));
    s.lvl['barr'] = 1;
    s.food = 500;
    expect(s.train(10), true);
    expect(s.train(1), false); // казарма 1 — 10 воинов
    final r = s.raid(0, Random(5))!;
    expect(r.lost > 0, true);
    final copy = GameState.decode(s.encode());
    expect(copy.troops, s.troops);
    expect(copy.camps.length, 3);
    expect(copy.lvl['barr'], 1);
  });
}
