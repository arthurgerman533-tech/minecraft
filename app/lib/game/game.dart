/// Игра в приложении PaxVanila: миссии дня, бонус за вход, усадьба (как в Clash of Clans),
/// набеги на лагеря с автобоем, колесо фортуны, викторина и код дня для награды на сервере.
/// Вся логика здесь, без Flutter: её проверяют тесты. Время передаётся параметром `now`.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Общий секрет с paxappcode.sk на сервере. Поменять в обоих местах сразу.
const appCodeSecret = 'PAX-MONOLITH-6';

/// День по Алматы (UTC+5), как в скриптах сервера: floor((unix + 18000) / 86400).
int dayKey(DateTime now) =>
    (now.toUtc().millisecondsSinceEpoch ~/ 1000 + 18000) ~/ 86400;

/// Код дня: первые 6 знаков SHA-256 от «секрет|ник в нижнем регистре|день», заглавными.
String appCode(String nick, int day) {
  final h = sha256
      .convert(utf8.encode('$appCodeSecret|${nick.trim().toLowerCase()}|$day'))
      .toString();
  return h.substring(0, 6).toUpperCase();
}

enum Res { gold, food, wood }

class Building {
  final String id, ru, en;
  final Res? res; // что производит
  final int perHour; // за уровень
  const Building(this.id, this.ru, this.en, [this.res, this.perHour = 0]);
}

const buildings = [
  Building('hall', 'Ратуша', 'Town hall'),
  Building('mine', 'Рудник', 'Mine', Res.gold, 20),
  Building('farm', 'Ферма', 'Farm', Res.food, 30),
  Building('mill', 'Лесопилка', 'Sawmill', Res.wood, 25),
  Building('store', 'Склад', 'Storehouse'),
  Building('barr', 'Казарма', 'Barracks'),
  Building('wall', 'Стены', 'Walls'),
];

Building buildingById(String id) => buildings.firstWhere((b) => b.id == id);

const maxLevel = 5;
const _costMul = [1, 3, 7, 15, 30];
const _timeMin = [1, 10, 60, 180, 480];

/// Цена улучшения до уровня [to]: (золото, лес).
(int, int) upgradeCost(String id, int to) {
  final m = _costMul[to - 1] * (id == 'hall' ? 2 : 1);
  return (50 * m, 40 * m);
}

Duration upgradeTime(String id, int to) =>
    Duration(minutes: _timeMin[to - 1] * (id == 'hall' ? 2 : 1));

/// Сколько часов копится доход: 6 ч + 3 ч за уровень склада.
int capHours(int storeLvl) => 6 + 3 * storeLvl;
int troopCap(int barrLvl) => 10 * barrLvl;
const troopFood = 10; // еды за воина

/// Лагерь варваров для набега.
class Camp {
  final String ru, en;
  final int level;
  const Camp(this.ru, this.en, this.level);
  int get defense => (8 * pow(level, 1.3)).round();
  int get lootGold => 60 * level;
  int get lootFood => 40 * level;
  int get lootWood => 40 * level;
  Map<String, dynamic> toJson() => {'ru': ru, 'en': en, 'l': level};
  static Camp fromJson(Map<String, dynamic> j) =>
      Camp(j['ru'], j['en'], j['l']);
}

const _campNames = [
  ('Стан Степной Орды', 'Steppe Horde camp'),
  ('Курган скифов', 'Scythian barrow'),
  ('Крепость даков', 'Dacian hillfort'),
  ('Оппидум галлов', 'Gaulish oppidum'),
  ('Лесной лагерь германцев', 'Germanic forest camp'),
  ('Фактория Карфагена', 'Carthaginian trading post'),
  ('Пиратская бухта Эллады', 'Hellenic pirate cove'),
];

/// Миссии в приложении.
class Mission {
  final String id, ru, en;
  final int goal, gems, gold;
  const Mission(this.id, this.ru, this.en, this.goal, this.gems, this.gold);
}

const missions = [
  Mission(
    'collect',
    'Собрать доход усадьбы 3 раза',
    'Collect estate income 3 times',
    3,
    3,
    100,
  ),
  Mission(
    'upgrade',
    'Начать улучшение постройки',
    'Start a building upgrade',
    1,
    5,
    100,
  ),
  Mission(
    'spin',
    'Крутить колесо фортуны',
    'Spin the wheel of fortune',
    1,
    3,
    50,
  ),
  Mission(
    'quiz',
    'Ответить верно на 3 вопроса викторины',
    'Answer 3 quiz questions correctly',
    3,
    5,
    150,
  ),
  Mission(
    'raid',
    'Победить в набеге на лагерь',
    'Win a raid on a camp',
    1,
    5,
    150,
  ),
  Mission('train', 'Обучить 10 воинов', 'Train 10 warriors', 10, 3, 100),
];

Mission missionById(String id) => missions.firstWhere((m) => m.id == id);

/// Бонус за вход по дням серии 1–7: (золото, кристаллы).
const dailyBonus = [
  (100, 1),
  (150, 1),
  (200, 2),
  (250, 2),
  (300, 3),
  (400, 3),
  (500, 20),
];

/// Колесо фортуны: подпись и вес.
class Prize {
  final String ru, en;
  final int weight, gold, food, wood, gems, troops;
  const Prize(
    this.ru,
    this.en,
    this.weight, {
    this.gold = 0,
    this.food = 0,
    this.wood = 0,
    this.gems = 0,
    this.troops = 0,
  });
}

const wheel = [
  Prize('100 золота', '100 gold', 30, gold: 100),
  Prize('200 еды', '200 food', 18, food: 200),
  Prize('200 леса', '200 wood', 18, wood: 200),
  Prize('250 золота', '250 gold', 14, gold: 250),
  Prize('3 кристалла', '3 gems', 8, gems: 3),
  Prize('5 воинов', '5 warriors', 6, troops: 5),
  Prize('500 золота', '500 gold', 4, gold: 500),
  Prize('ДЖЕКПОТ: 10 кристаллов', 'JACKPOT: 10 gems', 2, gems: 10),
];
const wheelPaidGems = 5;
const quizRewardedPerDay = 5;

class BattleResult {
  final bool win;
  final int stars, lost, gold, food, wood;
  final List<String> logRu, logEn;
  BattleResult(
    this.win,
    this.stars,
    this.lost,
    this.gold,
    this.food,
    this.wood,
    this.logRu,
    this.logEn,
  );
}

class GameState {
  Map<String, int> lvl = {'hall': 1, 'mine': 1};
  Map<String, int> upEnd = {}; // id -> время конца стройки (мс)
  int gold = 300, food = 200, wood = 200, gems = 10, troops = 0;
  Map<String, double> stock = {}; // накоплено, ещё не собрано
  int lastTick = 0; // мс
  int builders = 1;
  int day = -1;
  List<String> todays = [];
  Map<String, int> prog = {};
  Set<String> done = {};
  int bonusDay = -1, streak = 0;
  int spinDay = -1;
  int quizDay = -1, quizRewarded = 0;
  List<Camp> camps = [];
  int raidsWon = 0;
  String nick = '';
  List<String> events = []; // журнал: набеги варваров «код|мс»
  int eventsSeen = 0; // сколько записей журнала игрок уже видел

  int level(String id) => lvl[id] ?? 0;

  // ---------- время ----------

  /// Привести состояние к моменту [now]: закончить стройки, начислить доход, обновить миссии.
  void tick(DateTime now, {Random? rnd}) {
    final ms = now.millisecondsSinceEpoch;
    if (lastTick == 0) lastTick = ms;
    // стройки в порядке окончания
    final ends = upEnd.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    for (final e in ends) {
      if (e.value <= ms) {
        _accrue(e.value);
        lvl[e.key] = level(e.key) + 1;
        upEnd.remove(e.key);
      }
    }
    final away = ms - lastTick;
    _accrue(ms);
    if (away >= const Duration(hours: 4).inMilliseconds) {
      _barbarians(rnd ?? Random(), ms);
    }
    _newDay(dayKey(now), rnd ?? Random());
  }

  void _accrue(int until) {
    if (until <= lastTick) return;
    final h = (until - lastTick) / 3600000;
    final cap = capHours(level('store'));
    for (final b in buildings) {
      if (b.res == null) continue;
      final rate = b.perHour * level(b.id);
      if (rate == 0) continue;
      final v = (stock[b.res!.name] ?? 0) + rate * h;
      stock[b.res!.name] = min(v, (rate * cap).toDouble());
    }
    lastTick = until;
  }

  /// Пока игрока не было 4+ ч, варвары могли напасть на несобранный запас. Стены отбивают 20% за уровень.
  void _barbarians(Random rnd, int ms) {
    if (rnd.nextDouble() > 0.35) return;
    final total = stock.values.fold<double>(0, (a, b) => a + b);
    if (total < 50) return;
    if (rnd.nextDouble() < 0.2 * level('wall')) {
      _event('ok', ms);
      return;
    }
    for (final k in stock.keys.toList()) {
      stock[k] = stock[k]! * 0.8;
    }
    _event('lost', ms);
  }

  /// Журнал защиты: «код|время мс», новые сверху, не больше 10.
  void _event(String code, int ms) {
    events.insert(0, '$code|$ms');
    if (events.length > 10) events.removeLast();
  }

  void _newDay(int d, Random rnd) {
    if (day == d) return;
    day = d;
    final ids = missions.map((m) => m.id).toList()..shuffle(rnd);
    todays = ids.take(3).toList();
    prog = {};
    done = {};
    if (camps.isEmpty) {
      camps = [for (var i = 0; i < 3; i++) _newCamp(rnd, 1 + i)];
    }
  }

  Camp _newCamp(Random rnd, int level) {
    final n = _campNames[rnd.nextInt(_campNames.length)];
    return Camp(n.$1, n.$2, level);
  }

  // ---------- ресурсы ----------

  int stockOf(Res r) => (stock[r.name] ?? 0).floor();
  int get stockTotal => Res.values.fold(0, (a, r) => a + stockOf(r));

  /// Собрать накопленное. Возвращает (золото, еда, лес).
  (int, int, int) collect(DateTime now) {
    tick(now);
    final g = stockOf(Res.gold), f = stockOf(Res.food), w = stockOf(Res.wood);
    gold += g;
    food += f;
    wood += w;
    stock = {
      for (final r in Res.values) r.name: (stock[r.name] ?? 0) - stockOf(r),
    };
    if (g + f + w > 0) progress('collect');
    return (g, f, w);
  }

  int get busyBuilders => upEnd.length;

  /// Почему нельзя улучшить ('' — можно).
  String whyNot(String id, {bool en = false}) {
    final to = level(id) + 1;
    if (upEnd.containsKey(id)) return en ? 'upgrading' : 'строится';
    if (to > maxLevel) return en ? 'max level' : 'максимум';
    if (id != 'hall' && to > level('hall')) {
      return en ? 'needs Town hall $to' : 'нужна Ратуша $to';
    }
    if (busyBuilders >= builders) {
      return en ? 'builders busy' : 'строители заняты';
    }
    final (g, w) = upgradeCost(id, to);
    if (gold < g || wood < w) return en ? 'not enough' : 'не хватает';
    return '';
  }

  bool upgrade(String id, DateTime now) {
    tick(now);
    if (whyNot(id) != '') return false;
    final to = level(id) + 1;
    final (g, w) = upgradeCost(id, to);
    gold -= g;
    wood -= w;
    upEnd[id] = now.millisecondsSinceEpoch + upgradeTime(id, to).inMilliseconds;
    progress('upgrade');
    return true;
  }

  /// Ускорить стройку кристаллами: 1 кристалл за каждые 10 минут остатка.
  int speedupCost(String id, DateTime now) {
    final end = upEnd[id];
    if (end == null) return 0;
    final left = end - now.millisecondsSinceEpoch;
    return left <= 0 ? 0 : (left / 600000).ceil();
  }

  bool speedup(String id, DateTime now) {
    final c = speedupCost(id, now);
    if (c == 0 || gems < c) return false;
    gems -= c;
    upEnd[id] = now.millisecondsSinceEpoch;
    tick(now);
    return true;
  }

  static const builder2Gems = 50;
  bool buyBuilder() {
    if (builders >= 2 || gems < builder2Gems) return false;
    gems -= builder2Gems;
    builders = 2;
    return true;
  }

  int get troopRoom => max(0, troopCap(level('barr')) - troops);

  bool train(int n) {
    if (n <= 0 || n > troopRoom || food < n * troopFood) return false;
    food -= n * troopFood;
    troops += n;
    progress('train', n);
    return true;
  }

  // ---------- набеги (автобой) ----------

  double get armyPower => troops * (1 + 0.2 * level('barr'));

  /// Шанс победы над лагерем.
  double winChance(Camp c) {
    if (troops == 0) return 0;
    final p = armyPower, d = c.defense.toDouble();
    return (p / (p + d) * 1.3).clamp(0.05, 0.95);
  }

  BattleResult? raid(int i, Random rnd) {
    if (i < 0 || i >= camps.length || troops == 0) return null;
    final c = camps[i];
    final chance = winChance(c);
    final win = rnd.nextDouble() < chance;
    final ratio = armyPower / max(1, c.defense);
    final stars = !win ? 0 : (ratio >= 2 ? 3 : (ratio >= 1.2 ? 2 : 1));
    final lostShare = win ? (0.35 - 0.1 * stars).clamp(0.05, 0.3) : 0.6;
    final lost = min(troops, max(1, (troops * lostShare).round()));
    troops -= lost;
    final k = [0, 0.5, 0.75, 1.0][stars];
    final g = (c.lootGold * k).round(),
        f = (c.lootFood * k).round(),
        w = (c.lootWood * k).round();
    gold += g;
    food += f;
    wood += w;
    final logRu = <String>[
      'Войско (${troops + lost}) выступает на «${c.ru}»…',
      'Лучники лагеря открывают огонь.',
    ];
    final logEn = <String>[
      'The army (${troops + lost}) marches on «${c.en}»…',
      'Camp archers open fire.',
    ];
    if (win) {
      logRu.addAll([
        'Ворота пробиты!',
        'Победа: ${'★' * stars}. Потери: $lost.',
      ]);
      logEn.addAll([
        'The gates are breached!',
        'Victory: ${'★' * stars}. Losses: $lost.',
      ]);
      raidsWon++;
      progress('raid');
      camps[i] = _newCamp(rnd, c.level + 1);
    } else {
      logRu.addAll(['Стены выстояли.', 'Отступление. Потери: $lost.']);
      logEn.addAll(['The walls held.', 'Retreat. Losses: $lost.']);
    }
    return BattleResult(win, stars, lost, g, f, w, logRu, logEn);
  }

  // ---------- миссии и бонусы ----------

  void progress(String id, [int n = 1]) {
    if (!todays.contains(id) || done.contains(id)) return;
    final m = missionById(id);
    prog[id] = min(m.goal, (prog[id] ?? 0) + n);
    if (prog[id]! >= m.goal) {
      done.add(id);
      gems += m.gems;
      gold += m.gold;
    }
  }

  bool get allDone => todays.isNotEmpty && todays.every(done.contains);

  /// Код дня для /appcode на сервере (только когда выполнены все 3 миссии и указан ник).
  String? serverCode() =>
      allDone && nick.trim().isNotEmpty ? appCode(nick, day) : null;

  bool get bonusReady => bonusDay != day;

  /// День серии, который даст следующий (или уже полученный сегодня) бонус, 1–7.
  int get bonusStep {
    if (bonusDay == day) return (streak - 1) % 7 + 1;
    if (bonusDay == day - 1) return streak % 7 + 1;
    return 1;
  }

  (int, int)? claimBonus() {
    if (!bonusReady) return null;
    streak = bonusDay == day - 1 ? streak + 1 : 1;
    bonusDay = day;
    final b = dailyBonus[(streak - 1) % 7];
    gold += b.$1;
    gems += b.$2;
    return b;
  }

  bool get freeSpin => spinDay != day;

  Prize? spin(Random rnd) {
    if (!freeSpin) {
      if (gems < wheelPaidGems) return null;
      gems -= wheelPaidGems;
    }
    spinDay = day;
    final total = wheel.fold(0, (a, p) => a + p.weight);
    var r = rnd.nextInt(total);
    var prize = wheel.first;
    for (final p in wheel) {
      if (r < p.weight) {
        prize = p;
        break;
      }
      r -= p.weight;
    }
    gold += prize.gold;
    food += prize.food;
    wood += prize.wood;
    gems += prize.gems;
    troops += prize.troops;
    progress('spin');
    return prize;
  }

  int get quizLeft {
    if (quizDay != day) return quizRewardedPerDay;
    return max(0, quizRewardedPerDay - quizRewarded);
  }

  /// Ответ на вопрос: награда 50 золота за верный, пока не кончились 5 наград в день.
  int answer(bool correct) {
    if (quizDay != day) {
      quizDay = day;
      quizRewarded = 0;
    }
    if (!correct) return 0;
    progress('quiz');
    if (quizRewarded >= quizRewardedPerDay) return 0;
    quizRewarded++;
    gold += 50;
    return 50;
  }

  // ---------- сохранение ----------

  Map<String, dynamic> toJson() => {
    'v': 1,
    'lvl': lvl,
    'upEnd': upEnd,
    'gold': gold,
    'food': food,
    'wood': wood,
    'gems': gems,
    'troops': troops,
    'stock': stock,
    'lastTick': lastTick,
    'builders': builders,
    'day': day,
    'todays': todays,
    'prog': prog,
    'done': done.toList(),
    'bonusDay': bonusDay,
    'streak': streak,
    'spinDay': spinDay,
    'quizDay': quizDay,
    'quizRewarded': quizRewarded,
    'camps': [for (final c in camps) c.toJson()],
    'raidsWon': raidsWon,
    'nick': nick,
    'events': events,
    'eventsSeen': eventsSeen,
  };

  static GameState fromJson(Map<String, dynamic> j) {
    final s = GameState();
    Map<String, int> ints(dynamic m) => {
      for (final e in (m as Map? ?? {}).entries)
        e.key as String: (e.value as num).toInt(),
    };
    s.lvl = ints(j['lvl']);
    s.upEnd = ints(j['upEnd']);
    s.gold = j['gold'] ?? 0;
    s.food = j['food'] ?? 0;
    s.wood = j['wood'] ?? 0;
    s.gems = j['gems'] ?? 0;
    s.troops = j['troops'] ?? 0;
    s.stock = {
      for (final e in (j['stock'] as Map? ?? {}).entries)
        e.key as String: (e.value as num).toDouble(),
    };
    s.lastTick = j['lastTick'] ?? 0;
    s.builders = j['builders'] ?? 1;
    s.day = j['day'] ?? -1;
    s.todays = List<String>.from(j['todays'] ?? const []);
    s.prog = ints(j['prog']);
    s.done = Set<String>.from(j['done'] ?? const []);
    s.bonusDay = j['bonusDay'] ?? -1;
    s.streak = j['streak'] ?? 0;
    s.spinDay = j['spinDay'] ?? -1;
    s.quizDay = j['quizDay'] ?? -1;
    s.quizRewarded = j['quizRewarded'] ?? 0;
    s.camps = [
      for (final c in (j['camps'] as List? ?? const []))
        Camp.fromJson(Map<String, dynamic>.from(c)),
    ];
    s.raidsWon = j['raidsWon'] ?? 0;
    s.nick = j['nick'] ?? '';
    s.events = List<String>.from(j['events'] ?? const []);
    s.eventsSeen = j['eventsSeen'] ?? 0;
    return s;
  }

  String encode() => jsonEncode(toJson());
  static GameState decode(String s) =>
      fromJson(Map<String, dynamic>.from(jsonDecode(s)));
}
