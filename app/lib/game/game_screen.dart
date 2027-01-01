import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n.dart';
import 'game.dart';

const _saveKey = 'pxgame';

/// Вкладка «Игра»: Миссии, Усадьба, Набеги, Мини-игры.
class GameScreen extends StatefulWidget {
  final int initialTab;
  const GameScreen({super.key, this.initialTab = 0});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  GameState? g;
  Timer? timer;
  final rnd = Random();
  List<Map<String, dynamic>> quiz = [];

  @override
  void initState() {
    super.initState();
    _load();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (g == null || !mounted) return;
      setState(() => g!.tick(DateTime.now(), rnd: rnd));
    });
  }

  Future<void> _load() async {
    GameState s;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_saveKey);
      s = raw == null ? GameState() : GameState.decode(raw);
    } catch (_) {
      s = GameState();
    }
    s.tick(DateTime.now(), rnd: rnd);
    try {
      final q = jsonDecode(await rootBundle.loadString('assets/quiz.json'));
      quiz = [for (final x in q['questions']) Map<String, dynamic>.from(x)];
    } catch (_) {}
    if (!mounted) return;
    setState(() => g = s);
    _save();
    _showRaidNews();
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_saveKey, g!.encode());
    } catch (_) {}
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void act(VoidCallback f) {
    setState(f);
    _save();
  }

  void snack(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(s), duration: const Duration(seconds: 2)),
    );

  void _showRaidNews() {
    final s = g!;
    final fresh = s.events
        .where((e) => int.parse(e.split('|')[1]) > s.eventsSeen)
        .toList();
    if (fresh.isEmpty) return;
    s.eventsSeen = int.parse(s.events.first.split('|')[1]);
    _save();
    final lost = fresh.first.startsWith('lost');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      snack(
        lost
            ? t(
                'Пока вас не было, варвары разграбили 20% запаса! Улучшайте Стены.',
                'Barbarians looted 20% of your stock while you were away! Upgrade the Walls.',
              )
            : t(
                'Пока вас не было, варвары напали, но Стены выстояли!',
                'Barbarians attacked while you were away, but the Walls held!',
              ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = g;
    if (s == null) return const Center(child: CircularProgressIndicator());
    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialTab,
      child: Column(
        children: [
          _ResBar(s),
          TabBar(
            isScrollable: false,
            labelPadding: EdgeInsets.zero,
            tabs: [
              Tab(text: t('Миссии', 'Missions')),
              Tab(text: t('Усадьба', 'Estate')),
              Tab(text: t('Набеги', 'Raids')),
              Tab(text: t('Игры', 'Games')),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _missionsTab(s),
                _estateTab(s),
                _raidsTab(s),
                _gamesTab(s),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Миссии ----------

  Widget _missionsTab(GameState s) {
    final cs = Theme.of(context).colorScheme;
    final code = s.serverCode();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _Section(t('Бонус за вход', 'Daily bonus')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var i = 1; i <= 7; i++)
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color:
                                i < s.bonusStep ||
                                    (i == s.bonusStep && !s.bonusReady)
                                ? cs.primary.withValues(alpha: .35)
                                : (i == s.bonusStep
                                      ? cs.primary.withValues(alpha: .15)
                                      : cs.surfaceContainerHighest),
                            border: Border.all(
                              color: i == s.bonusStep
                                  ? cs.primary
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '$i',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Icon(
                                i == 7 ? Icons.diamond : Icons.monetization_on,
                                size: 16,
                                color: i == 7 ? Colors.cyan : Colors.amber,
                              ),
                              Text(
                                i == 7 ? '20' : '${dailyBonus[i - 1].$1}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: s.bonusReady
                        ? () => act(() {
                            final b = s.claimBonus()!;
                            snack(
                              t(
                                '+${b.$1} золота и +${b.$2} кристаллов',
                                '+${b.$1} gold and +${b.$2} gems',
                              ),
                            );
                          })
                        : null,
                    child: Text(
                      s.bonusReady
                          ? t(
                              'Забрать: день ${s.bonusStep} из 7',
                              'Claim: day ${s.bonusStep} of 7',
                            )
                          : t(
                              'Получено. Новый бонус после 00:00',
                              'Claimed. Next bonus after midnight',
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        _Section(t('Миссии дня', 'Daily missions')),
        for (final id in s.todays) _missionCard(s, missionById(id)),
        const SizedBox(height: 4),
        Text(
          t(
            'Новые миссии каждый день в 00:00 по Алматы.',
            'New missions every day at 00:00 Almaty time.',
          ),
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
        ),
        _Section(t('Награда на сервере', 'Server reward')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t(
                    'Выполните все 3 миссии — приложение даст код дня. Введите его в игре: /appcode КОД — и получите 100\$ на сервере.',
                    'Complete all 3 missions and the app gives a code of the day. Type it in game: /appcode CODE to get \$100 on the server.',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: s.nick,
                  decoration: InputDecoration(
                    labelText: t(
                      'Ваш ник в Minecraft',
                      'Your Minecraft nickname',
                    ),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => act(() => s.nick = v.trim()),
                ),
                const SizedBox(height: 10),
                if (code != null)
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: '/appcode $code'));
                      snack(
                        t(
                          'Скопировано: /appcode $code',
                          'Copied: /appcode $code',
                        ),
                      );
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: cs.primary),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '/appcode $code',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                            ),
                          ),
                          Text(
                            t('нажмите, чтобы скопировать', 'tap to copy'),
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Text(
                    s.nick.isEmpty
                        ? t(
                            'Впишите ник, чтобы получить код.',
                            'Enter your nickname to get the code.',
                          )
                        : t(
                            'Выполнено ${s.done.length} из 3 миссий.',
                            '${s.done.length} of 3 missions done.',
                          ),
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _missionCard(GameState s, Mission m) {
    final p = s.prog[m.id] ?? 0;
    final ok = s.done.contains(m.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: Icon(
            ok ? Icons.check_circle : Icons.flag_outlined,
            color: ok ? Colors.green : null,
          ),
          title: Text(
            t(m.ru, m.en),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              decoration: ok ? TextDecoration.lineThrough : null,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: p / m.goal,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
                const SizedBox(height: 4),
                Text(
                  '$p / ${m.goal}   ·   +${m.gold} ${t('золота', 'gold')}, +${m.gems} ${t('крист.', 'gems')}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Усадьба ----------

  Widget _estateTab(GameState s) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final cap = capHours(s.level('store'));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t(
                    'Накопилось, пока вас не было',
                    'Piled up while you were away',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _Res(
                      Icons.monetization_on,
                      Colors.amber,
                      s.stockOf(Res.gold),
                    ),
                    _Res(Icons.grass, Colors.lightGreen, s.stockOf(Res.food)),
                    _Res(
                      Icons.forest,
                      Colors.brown.shade300,
                      s.stockOf(Res.wood),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  t(
                    'Копится до $cap ч (больше — улучшайте Склад).',
                    'Piles up to $cap h (upgrade the Storehouse for more).',
                  ),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.inventory_2_outlined),
                    onPressed: s.stockTotal > 0
                        ? () => act(() {
                            final (a, b, c) = s.collect(DateTime.now());
                            snack(
                              t(
                                'Собрано: $a золота, $b еды, $c леса',
                                'Collected: $a gold, $b food, $c wood',
                              ),
                            );
                          })
                        : null,
                    label: Text(t('Собрать всё', 'Collect all')),
                  ),
                ),
              ],
            ),
          ),
        ),
        _Section(
          '${t('Постройки', 'Buildings')} · ${t('строители', 'builders')} ${s.builders - s.busyBuilders}/${s.builders}',
        ),
        for (final b in buildings) _buildingCard(s, b, now),
        if (s.builders < 2)
          OutlinedButton.icon(
            icon: const Icon(Icons.engineering),
            onPressed: s.gems >= GameState.builder2Gems
                ? () => act(() => s.buyBuilder())
                : null,
            label: Text(
              t(
                'Нанять второго строителя · ${GameState.builder2Gems} кристаллов',
                'Hire a second builder · ${GameState.builder2Gems} gems',
              ),
            ),
          ),
      ],
    );
  }

  String _what(String id, int l) {
    final b = buildingById(id);
    switch (id) {
      case 'hall':
        return t('открывает уровни до $l', 'unlocks levels up to $l');
      case 'store':
        return t('копится ${capHours(l)} ч', 'stores ${capHours(l)} h');
      case 'barr':
        return t(
          '${troopCap(l)} воинов, сила +${20 * l}%',
          '${troopCap(l)} warriors, power +${20 * l}%',
        );
      case 'wall':
        return t(
          'отбивает варваров: ${20 * l}%',
          'repels barbarians: ${20 * l}%',
        );
    }
    final unit = {
      Res.gold: t('золота', 'gold'),
      Res.food: t('еды', 'food'),
      Res.wood: t('леса', 'wood'),
    }[b.res]!;
    return t('${b.perHour * l} $unit в час', '${b.perHour * l} $unit per hour');
  }

  Widget _buildingCard(GameState s, Building b, DateTime now) {
    final l = s.level(b.id);
    final end = s.upEnd[b.id];
    Widget trailing;
    String sub = l == 0 ? t('не построено', 'not built') : _what(b.id, l);
    if (end != null) {
      final total = upgradeTime(b.id, l + 1).inMilliseconds;
      final left = max(0, end - now.millisecondsSinceEpoch);
      final c = s.speedupCost(b.id, now);
      sub =
          '${t('строится', 'upgrading')} → ${l + 1}: ${_dur(Duration(milliseconds: left))}';
      trailing = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 70,
            child: LinearProgressIndicator(value: 1 - left / total),
          ),
          TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: s.gems >= c
                ? () => act(() => s.speedup(b.id, DateTime.now()))
                : null,
            child: Text('⚡ $c💎'),
          ),
        ],
      );
    } else if (l >= maxLevel) {
      trailing = Text(t('макс.', 'max'));
    } else {
      final (gc, wc) = upgradeCost(b.id, l + 1);
      final why = s.whyNot(b.id, en: isEn);
      trailing = FilledButton.tonal(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: why == '' ? () => _confirmUpgrade(s, b) : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l == 0 ? t('Построить', 'Build') : t('Улучшить', 'Upgrade'),
              style: const TextStyle(fontSize: 12),
            ),
            Text(
              why == '' || why == 'не хватает' || why == 'not enough'
                  ? '$gc🪙 $wc🪵'
                  : why,
              style: const TextStyle(fontSize: 10),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: CircleAvatar(
            child: Text(
              '$l',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          title: Text(
            t(b.ru, b.en),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(sub),
          trailing: trailing,
        ),
      ),
    );
  }

  void _confirmUpgrade(GameState s, Building b) {
    final to = s.level(b.id) + 1;
    final (gc, wc) = upgradeCost(b.id, to);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${t(b.ru, b.en)} → $to'),
        content: Text(
          '${_what(b.id, to)}.\n\n${t('Цена', 'Cost')}: $gc ${t('золота', 'gold')}, $wc ${t('леса', 'wood')}\n${t('Время', 'Time')}: ${_dur(upgradeTime(b.id, to))}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Отмена', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              act(() => s.upgrade(b.id, DateTime.now()));
            },
            child: Text(t('Строить', 'Build')),
          ),
        ],
      ),
    );
  }

  // ---------- Набеги ----------

  Widget _raidsTab(GameState s) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t('Войско', 'Army')}: ${s.troops} / ${troopCap(s.level('barr'))}   ·   ${t('сила', 'power')} ${s.armyPower.round()}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  s.level('barr') == 0
                      ? t(
                          'Постройте Казарму в усадьбе, чтобы обучать воинов.',
                          'Build Barracks in your estate to train warriors.',
                        )
                      : t(
                          'Воин стоит $troopFood еды. Бой идёт сам: вы выбираете цель, войско сражается.',
                          'A warrior costs $troopFood food. The battle plays itself: you pick a target, the army fights.',
                        ),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final n in [1, 5, 10])
                      OutlinedButton(
                        onPressed: s.troopRoom >= n && s.food >= n * troopFood
                            ? () => act(() => s.train(n))
                            : null,
                        child: Text('+$n (${n * troopFood}🌾)'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        _Section(t('Лагеря варваров', 'Barbarian camps')),
        for (var i = 0; i < s.camps.length; i++) _campCard(s, i),
        _Section(t('Журнал защиты', 'Defense log')),
        if (s.events.isEmpty)
          Text(
            t(
              'На усадьбу ещё не нападали.',
              'Your estate has not been attacked yet.',
            ),
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
        for (final e in s.events.take(5))
          Text(
            '${_ago(int.parse(e.split('|')[1]))}: ${e.startsWith('lost') ? t('варвары унесли 20% запаса', 'barbarians took 20% of the stock') : t('Стены отбили варваров', 'the Walls repelled barbarians')}',
          ),
        const SizedBox(height: 4),
        Text(
          t(
            'Варвары могут напасть, если не заходить 4+ часа. Собирайте запас чаще и стройте Стены.',
            'Barbarians may attack if you stay away 4+ hours. Collect often and build Walls.',
          ),
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _campCard(GameState s, int i) {
    final c = s.camps[i];
    final ch = (s.winChance(c) * 100).round();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: Colors.red.withValues(alpha: .2),
            child: Text('${c.level}'),
          ),
          title: Text(
            t(c.ru, c.en),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${t('защита', 'defense')} ${c.defense} · ${t('добыча до', 'loot up to')} ${c.lootGold}🪙 ${c.lootFood}🌾 ${c.lootWood}🪵\n${t('шанс', 'chance')} $ch%',
          ),
          isThreeLine: true,
          trailing: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: s.troops > 0 ? () => _battle(s, i) : null,
            child: Text(t('В бой', 'Attack')),
          ),
        ),
      ),
    );
  }

  Future<void> _battle(GameState s, int i) async {
    final r = s.raid(i, rnd);
    if (r == null) return;
    _save();
    setState(() {});
    final lines = isEn ? r.logEn : r.logRu;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _BattleDialog(lines: lines, result: r),
    );
  }

  // ---------- Мини-игры ----------

  Widget _gamesTab(GameState s) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _Section(t('Колесо фортуны', 'Wheel of fortune')),
        _WheelCard(
          free: s.freeSpin,
          canPay: s.gems >= wheelPaidGems,
          onSpin: () {
            final p = s.spin(rnd);
            _save();
            return p;
          },
          onDone: () => setState(() {}),
        ),
        _Section(t('Викторина Монолита', 'Monolith quiz')),
        if (quiz.isEmpty)
          Text(t('Вопросы не загрузились.', 'Questions failed to load.'))
        else
          _QuizCard(
            questions: quiz,
            rewardsLeft: s.quizLeft,
            onAnswer: (ok) {
              final got = s.answer(ok);
              _save();
              setState(() {});
              return got;
            },
          ),
      ],
    );
  }
}

String _dur(Duration d) {
  if (d.inHours > 0) {
    return t(
      '${d.inHours} ч ${d.inMinutes % 60} мин',
      '${d.inHours}h ${d.inMinutes % 60}m',
    );
  }
  if (d.inMinutes > 0) {
    return t(
      '${d.inMinutes} мин ${d.inSeconds % 60} с',
      '${d.inMinutes}m ${d.inSeconds % 60}s',
    );
  }
  return t('${d.inSeconds} с', '${d.inSeconds}s');
}

String _ago(int ms) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inDays > 0) return t('${d.inDays} дн. назад', '${d.inDays}d ago');
  if (d.inHours > 0) return t('${d.inHours} ч назад', '${d.inHours}h ago');
  return t('${d.inMinutes} мин назад', '${d.inMinutes}m ago');
}

class _Section extends StatelessWidget {
  final String text;
  const _Section(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.4,
      ),
    ),
  );
}

class _Res extends StatelessWidget {
  final IconData icon;
  final Color color;
  final int value;
  const _Res(this.icon, this.color, this.value);
  @override
  Widget build(BuildContext context) => Expanded(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            '$value',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _ResBar extends StatelessWidget {
  final GameState s;
  const _ResBar(this.s);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    color: Theme.of(context).colorScheme.surfaceContainerHigh,
    child: Row(
      children: [
        _Res(Icons.monetization_on, Colors.amber, s.gold),
        _Res(Icons.grass, Colors.lightGreen, s.food),
        _Res(Icons.forest, Colors.brown.shade300, s.wood),
        _Res(Icons.diamond, Colors.cyan, s.gems),
        _Res(Icons.shield, Colors.redAccent, s.troops),
      ],
    ),
  );
}

/// Автобой: строки появляются по очереди, затем итог.
class _BattleDialog extends StatefulWidget {
  final List<String> lines;
  final BattleResult result;
  const _BattleDialog({required this.lines, required this.result});
  @override
  State<_BattleDialog> createState() => _BattleDialogState();
}

class _BattleDialogState extends State<_BattleDialog> {
  int shown = 0;
  Timer? tm;
  @override
  void initState() {
    super.initState();
    tm = Timer.periodic(const Duration(milliseconds: 700), (x) {
      if (!mounted) return;
      setState(() => shown++);
      if (shown >= widget.lines.length) x.cancel();
    });
  }

  @override
  void dispose() {
    tm?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final fin = shown >= widget.lines.length;
    return AlertDialog(
      title: Text(
        fin
            ? (r.win ? t('Победа!', 'Victory!') : t('Поражение', 'Defeat'))
            : t('Идёт бой…', 'Battle in progress…'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: shown / widget.lines.length),
          const SizedBox(height: 12),
          for (final l in widget.lines.take(shown))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('⚔ $l'),
            ),
          if (fin && r.win) ...[
            const SizedBox(height: 8),
            Text(
              '★' * r.stars + '☆' * (3 - r.stars),
              style: const TextStyle(fontSize: 30, color: Colors.amber),
            ),
            Text(
              t(
                'Добыча: ${r.gold} золота, ${r.food} еды, ${r.wood} леса',
                'Loot: ${r.gold} gold, ${r.food} food, ${r.wood} wood',
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (fin)
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
      ],
    );
  }
}

class _WheelCard extends StatefulWidget {
  final bool free, canPay;
  final Prize? Function() onSpin;
  final VoidCallback onDone;
  const _WheelCard({
    required this.free,
    required this.canPay,
    required this.onSpin,
    required this.onDone,
  });
  @override
  State<_WheelCard> createState() => _WheelCardState();
}

class _WheelCardState extends State<_WheelCard> {
  String shown = '?';
  bool spinning = false;
  double turns = 0;
  final rnd = Random();

  Future<void> go() async {
    final p = widget.onSpin();
    if (p == null) return;
    setState(() {
      spinning = true;
      turns += 4 + rnd.nextDouble();
    });
    for (var i = 0; i < 14; i++) {
      await Future.delayed(Duration(milliseconds: 60 + i * 12));
      if (!mounted) return;
      setState(
        () => shown = t(
          wheel[rnd.nextInt(wheel.length)].ru,
          wheel[rnd.nextInt(wheel.length)].en,
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      shown = t(p.ru, p.en);
      spinning = false;
    });
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            AnimatedRotation(
              turns: turns,
              duration: const Duration(milliseconds: 1800),
              curve: Curves.easeOutCubic,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [
                      Colors.amber,
                      Colors.redAccent,
                      Colors.cyan,
                      Colors.lightGreen,
                      Colors.purpleAccent,
                      Colors.amber,
                    ],
                  ),
                  border: Border.all(color: cs.primary, width: 4),
                ),
                child: const Icon(Icons.star, color: Colors.white, size: 36),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              shown,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: spinning ? cs.onSurfaceVariant : cs.primary,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: spinning || (!widget.free && !widget.canPay)
                  ? null
                  : go,
              child: Text(
                widget.free
                    ? t('Крутить бесплатно', 'Spin for free')
                    : t(
                        'Крутить за $wheelPaidGems💎',
                        'Spin for $wheelPaidGems💎',
                      ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t(
                '1 бесплатное вращение в день. Джекпот: 10 кристаллов.',
                '1 free spin a day. Jackpot: 10 gems.',
              ),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuizCard extends StatefulWidget {
  final List<Map<String, dynamic>> questions;
  final int rewardsLeft;
  final int Function(bool ok) onAnswer;
  const _QuizCard({
    required this.questions,
    required this.rewardsLeft,
    required this.onAnswer,
  });
  @override
  State<_QuizCard> createState() => _QuizCardState();
}

class _QuizCardState extends State<_QuizCard> {
  final rnd = Random();
  late Map<String, dynamic> q = _pick();
  late List<int> order = _shuffle();
  int? chosen;
  int got = 0;

  List<int> _shuffle() =>
      List.generate((q['options'] as List).length, (i) => i)..shuffle(rnd);
  Map<String, dynamic> _pick() =>
      widget.questions[rnd.nextInt(widget.questions.length)];
  String loc(dynamic v) =>
      v is Map ? (v[lang] ?? v['ru'] ?? '').toString() : '$v';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final raw = (q['options'] as List).map(loc).toList();
    final opts = [for (final i in order) raw[i]];
    final ans = order.indexOf(q['answer'] as int);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              loc(q['q']),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < opts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    backgroundColor: chosen == null
                        ? null
                        : (i == ans
                              ? Colors.green.withValues(alpha: .25)
                              : (i == chosen
                                    ? Colors.red.withValues(alpha: .25)
                                    : null)),
                  ),
                  onPressed: chosen != null
                      ? null
                      : () => setState(() {
                          chosen = i;
                          got = widget.onAnswer(i == ans);
                        }),
                  child: Text(opts[i]),
                ),
              ),
            if (chosen != null) ...[
              Text(
                chosen == ans
                    ? (got > 0
                          ? t('Верно! +$got золота', 'Correct! +$got gold')
                          : t('Верно!', 'Correct!'))
                    : t('Неверно.', 'Wrong.'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: chosen == ans ? Colors.green : Colors.redAccent,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                loc(q['why']),
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () => setState(() {
                  q = _pick();
                  order = _shuffle();
                  chosen = null;
                }),
                child: Text(t('Следующий вопрос', 'Next question')),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              t(
                'Наград за сегодня осталось: ${widget.rewardsLeft}',
                'Rewards left today: ${widget.rewardsLeft}',
              ),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
