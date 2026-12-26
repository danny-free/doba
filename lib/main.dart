// Doba: доба як циферблат на 24 години.
// Північ угорі, полудень унизу. Запуск: dartpad.dev або `flutter run`.

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const DayCircleApp());

// ───────────────────────── Час ─────────────────────────

const int kDay = 1440; // хвилин у добі

/// Крок прилипання в хвилинах, вибирається в налаштуваннях.
int get kStep => prefs.step;

/// Налаштування додатка. Зберігаються разом із днями.
class Prefs {
  String theme = 'auto';
  int step = 15;
  bool remind = true;
  int lead = 5;
  bool evening = false;

  Map<String, Object> toJson() => {
        'theme': theme,
        'look': 2,
        'step': step,
        'remind': remind,
        'lead': lead,
        'evening': evening,
      };

  void read(Map<String, dynamic>? m) {
    theme = m?['look'] == 2 ? m!['theme'] as String : 'auto';
    step = m?['step'] as int? ?? 15;
    remind = m?['remind'] as bool? ?? true;
    lead = m?['lead'] as int? ?? 5;
    evening = m?['evening'] as bool? ?? false;
  }
}

final Prefs prefs = Prefs();

int wrap(int m) => m % kDay;

String clock(int m) {
  final v = wrap(m);
  return '${(v ~/ 60).toString().padLeft(2, '0')}:'
      '${(v % 60).toString().padLeft(2, '0')}';
}

String span(int m) {
  final h = m ~/ 60;
  final r = m % 60;
  if (h == 0) return '$r хв';
  if (r == 0) return '$h год';
  return '$h год $r хв';
}

// ──────────────────────── Модель ────────────────────────

class Task {
  Task(this.title, this.start, this.dur, this.color, this.icon);

  String title;
  int start;
  int dur;
  Color color;
  IconData icon;
  int shift = 0; // зсув малюнка, щоб він не стрибав при розтягуванні

  int get end => wrap(start + dur);
  String get name => title.trim().toLowerCase();
  bool covers(int minute) => wrap(minute - start) < dur;
  bool meets(Task o) =>
      wrap(o.start - start) < dur || wrap(start - o.start) < o.dur;
  bool get isSleep =>
      icon == Icons.bedtime_rounded || title.trim().toLowerCase() == 'сон';

  Task copy() => Task(title, start, dur, color, icon)..shift = shift;

  List<Object> toJson() => [
        title,
        start,
        dur,
        math.max(0, kColors.indexOf(color)),
        math.max(0, kIcons.indexOf(icon)),
      ];

  static Task fromJson(List raw) => Task(
        raw[0] as String,
        raw[1] as int,
        raw[2] as int,
        kColors[(raw[3] as int) % kColors.length],
        kIcons[(raw[4] as int) % kIcons.length],
      );
}

/// Темний колір значків поверх кольорових справ.
const Color kOnTask = Color(0xFF151A2C);

const List<IconData> kIcons = [
  Icons.star_rounded,
  Icons.bedtime_rounded,
  Icons.work_rounded,
  Icons.restaurant_rounded,
  Icons.fitness_center_rounded,
  Icons.directions_walk_rounded,
  Icons.menu_book_rounded,
  Icons.weekend_rounded,
  Icons.coffee_rounded,
  Icons.shopping_bag_rounded,
  Icons.directions_car_rounded,
  Icons.favorite_rounded,
];

// ─────────────────────── Збереження ───────────────────────
// Дані лежать у пам'яті браузера. Для версії під iPhone чи Android досить
// замінити read і write у класі Store на пакет shared_preferences.

@JS('localStorage')
external _Box get _box;

extension type _Box(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
}

// Фарбує смугу з годинником телефона в колір верху екрана.
// Функція живе у web/index.html; у DartPad її немає, тоді нічого не робимо.
@JS('dobaTint')
external JSFunction? get _tintFn;
String? _tinted;
void tint(BuildContext context, Color c) {
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
  final hex = _hex(c);
  final key = '$hex ${prefs.theme} ${DateTime.now().day}';
  if (key == _tinted) return;
  _tinted = key;
  // Кольори неба на всю добу, щоб наступний запуск одразу мав правильний.
  final plan = [
    for (var m = 0; m < kDay; m += 15) _hex(Heaven.of(m).top),
  ].join(',');
  _tintFn?.callAsFunction(null, hex.toJS, plan.toJS);
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

const List<String> kTemplates = ['Будній', 'Вихідний', 'Свій'];

class Store {
  static const _key = 'day_circle_v1';

  final Map<String, List<Task>> templates = _defaults();

  static Map<String, List<Task>> _defaults() => {
    'Будній': [
      Task('Сон', 23 * 60, 8 * 60, kColors[0], Icons.bedtime_rounded),
      Task('Сніданок', 7 * 60 + 30, 30, kColors[2], Icons.coffee_rounded),
      Task('Робота', 9 * 60, 4 * 60, kColors[4], Icons.work_rounded),
      Task('Обід', 13 * 60, 45, kColors[2], Icons.restaurant_rounded),
      Task('Робота', 14 * 60, 4 * 60, kColors[4], Icons.work_rounded),
      Task('Спорт', 19 * 60, 60, kColors[1], Icons.fitness_center_rounded),
    ],
    'Вихідний': [
      Task('Сон', 0, 9 * 60, kColors[0], Icons.bedtime_rounded),
      Task('Сніданок', 9 * 60 + 30, 45, kColors[2], Icons.coffee_rounded),
      Task('Прогулянка', 11 * 60, 120, kColors[3],
          Icons.directions_walk_rounded),
      Task('Обід', 13 * 60 + 30, 60, kColors[2], Icons.restaurant_rounded),
      Task('Відпочинок', 15 * 60, 180, kColors[6], Icons.weekend_rounded),
    ],
    'Свій': [],
  };

  /// Дата → [план, факт].
  final Map<String, List<List<Task>>> days = {};

  static String keyOf(DateTime d) => '${d.year}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static List<Task> _tasks(Object? raw) =>
      [for (final e in raw as List) Task.fromJson(e as List)];

  void load() {
    try {
      final text = _box.getItem(_key);
      if (text != null) restore(text);
    } catch (_) {
      // Браузер не дає доступу до пам'яті: працюємо без збереження.
    }
  }

  String export() =>
      jsonEncode({'templates': templates, 'days': days, 'prefs': prefs});

  /// Читає збережений текст. Якщо він пошкоджений, нічого не змінює.
  bool restore(String text) {
    try {
      final data = jsonDecode(text) as Map<String, dynamic>;
      final newTemplates = {
        for (final e in (data['templates'] as Map<String, dynamic>).entries)
          e.key: _tasks(e.value),
      };
      final newDays = {
        for (final e in (data['days'] as Map<String, dynamic>).entries)
          e.key: [for (final layer in e.value as List) _tasks(layer)],
      };
      prefs.read(data['prefs'] as Map<String, dynamic>?);
      templates
        ..clear()
        ..addAll(_defaults())
        ..addAll(newTemplates);
      days
        ..clear()
        ..addAll(newDays);
      return true;
    } catch (_) {
      return false;
    }
  }

  void reset() {
    prefs.read(null);
    days.clear();
    templates
      ..clear()
      ..addAll(_defaults());
  }

  bool save() {
    // Тримаємо приблизно рік історії.
    final keys = days.keys.toList()..sort();
    for (var i = 0; i < keys.length - 370; i++) {
      days.remove(keys[i]);
    }
    try {
      _box.setItem(_key, export());
      return true;
    } catch (_) {
      return false;
    }
  }
}

class DayPlan {
  DayPlan(this.tasks);

  final List<Task> tasks;

  List<Task> copy() => [for (final t in tasks) t.copy()];

  void replaceWith(List<Task> other) {
    tasks
      ..clear()
      ..addAll([for (final t in other) t.copy()]);
  }

  /// Скільки справ припадає на кожну хвилину доби.
  List<int> get load {
    final n = List.filled(kDay, 0);
    for (final t in tasks) {
      for (var i = 0; i < t.dur; i++) {
        n[wrap(t.start + i)]++;
      }
    }
    return n;
  }

  /// Вільні проміжки: початок і тривалість.
  List<(int, int)> get gaps {
    final n = load;
    final first = n.indexWhere((v) => v > 0);
    if (first < 0) return [(0, kDay)];
    final result = <(int, int)>[];
    var run = 0;
    for (var k = 1; k <= kDay; k++) {
      final m = wrap(first + k);
      if (n[m] == 0) {
        run++;
      } else if (run > 0) {
        result.add((wrap(m - run), run));
        run = 0;
      }
    }
    return result;
  }

  /// Справи, що йдуть одночасно з [t].
  List<Task> clash(Task t) =>
      [for (final o in tasks) if (!identical(o, t) && o.meets(t)) o];

  /// Подовжує [t] на [by] хвилин і зсуває все, що починається після неї, до
  /// самого сну. Якщо тісно, спершу стискає вільні проміжки. Паралельні
  /// справи лишаються паралельними. Повертає нові початки або null, коли
  /// місця не вистачає.
  Map<Task, int>? push(Task t, int by) {
    int rel(Task o) => wrap(o.start - t.start);

    var limit = t.isSleep || t.start + t.dur > kDay ? kDay : kDay - t.start;
    if (!t.isSleep) {
      final sleeps = [
        for (final o in tasks)
          if (!identical(o, t) && o.isSleep && rel(o) >= t.dur) rel(o),
      ];
      if (sleeps.isNotEmpty) limit = sleeps.reduce(math.min);
    }

    final later = [
      for (final o in tasks)
        if (!identical(o, t) &&
            !o.isSleep &&
            rel(o) >= t.dur &&
            rel(o) < limit)
          o,
    ]..sort((a, b) => rel(b).compareTo(rel(a)));
    for (final o in later) {
      limit = math.max(limit, rel(o) + o.dur);
    }
    if (t.dur + by > limit) return null;

    final moved = <Task, int>{};
    for (final o in later) {
      var at = math.min(rel(o) + by, limit - o.dur);
      for (final p in moved.keys) {
        if (rel(p) >= rel(o) + o.dur) at = math.min(at, moved[p]! - o.dur);
      }
      if (at < t.dur + by) return null;
      moved[o] = at;
    }
    return moved.map((o, at) => MapEntry(o, wrap(t.start + at)));
  }

  /// Найближча справа, що ще не почалася.
  Task? next(int now) {
    Task? best;
    for (final t in tasks) {
      if (t.covers(now)) continue;
      if (best == null || wrap(t.start - now) < wrap(best.start - now)) {
        best = t;
      }
    }
    return best;
  }

  /// Найближчий вільний початок від [now], де є хоча б [need] хвилин.
  int? slot(int now, int need) {
    final first = (now / kStep).ceil() * kStep;
    for (var k = 0; k < kDay; k += kStep) {
      final s = wrap(first + k);
      if (fits(null, s, need)) return s;
    }
    return null;
  }

  int get free => load.where((n) => n == 0).length;

  List<Task> at(int minute) =>
      [for (final t in tasks) if (t.covers(minute)) t];

  bool fits(Task? self, int start, int dur) {
    for (final o in tasks) {
      if (identical(o, self)) continue;
      if (wrap(o.start - start) < dur) return false;
      if (wrap(start - o.start) < o.dur) return false;
    }
    return true;
  }

  /// Скільки місця вперед від [start] до найближчої справи.
  int roomAfter(Task? self, int start) {
    var room = kDay;
    for (final o in tasks) {
      if (identical(o, self)) continue;
      room = math.min(room, wrap(o.start - start));
    }
    return room;
  }

  List<Task> get sorted =>
      [...tasks]..sort((a, b) => a.start.compareTo(b.start));
}

// ──────────────────────── Вигляд ────────────────────────

/// Удень застосунок світлий, увечері й уночі темний.
ThemeData themeFor(Sky sky) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF2F6F7D),
        brightness: sky.brightness,
      ),
    );

class DayCircleApp extends StatelessWidget {
  const DayCircleApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
        title: 'Doba',
        debugShowCheckedModeBanner: false,
        home: HomePage(),
      );
}

// ──────────────────────── Екран ────────────────────────

enum DragMode { none, move, resizeStart, resizeEnd, create }

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  final Store store = Store();
  DayPlan plan = DayPlan([]);
  DayPlan fact = DayPlan([]);
  bool showFact = false;
  bool listOpen = false;
  final GlobalKey<ScaffoldState> shell = GlobalKey<ScaffoldState>();
  DateTime day = _date(0);
  String saved = '';
  bool warned = false;

  late final AnimationController intro;
  late final Timer ticker;

  Task? selected;
  int now = _readClock();
  DateTime today = _date(0);

  /// Шар, який зараз на великому кільці.
  DayPlan get cur => showFact ? fact : plan;
  DayPlan get other => showFact ? plan : fact;

  bool get isToday => day == _date(0);
  bool get isFuture => day.isAfter(_date(0));

  /// Скільки хвилин цього дня вже минуло.
  int get cut => isToday ? now : (isFuture ? 0 : kDay);

  bool _active(Task t) => isToday && t.covers(now);

  static DateTime _date(int shift) {
    final t = DateTime.now();
    return DateTime(t.year, t.month, t.day + shift);
  }

  void _open(DateTime d) {
    final weekend = d.weekday >= DateTime.saturday;
    final layers = store.days[Store.keyOf(d)];
    final past = d.isBefore(_date(0));
    day = d;
    selected = null;
    showFact = false;
    plan = DayPlan([]);
    fact = DayPlan([]);
    if (layers != null && layers.length == 2) {
      plan.replaceWith(layers[0]);
      fact.replaceWith(layers[1]);
    } else if (!past) {
      plan.replaceWith(store.templates[weekend ? 'Вихідний' : 'Будній']!);
    }
    // Сьогоднішній день зберігаємо одразу, решту лише після змін.
    saved = isToday && layers == null ? '' : _snapshot();
    _persist();
  }

  /// Нагадування за хвилини після [from] і до [to] включно.
  void _remind(int from, int to) {
    bool due(int m) => m > from && m <= to;
    final today =
        isToday ? plan.tasks : store.days[Store.keyOf(_date(0))]?.first ?? [];
    final lines = [
      if (prefs.remind)
        for (final t in today)
          if (due(wrap(t.start - prefs.lead)))
            prefs.lead == 0
                ? 'Час для «${t.title}»'
                : '«${t.title}» через ${prefs.lead} хв',
      if (prefs.evening && due(21 * 60 + 30))
        'Як минув день? Порівняй його з планом.',
    ];
    if (lines.isEmpty) return;
    HapticFeedback.heavyImpact();
    _say(lines.join('\n'), seconds: 12);
  }

  void _settings() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SettingsPage(
        store: store,
        onChanged: () {
          setState(() {});
          _write();
        },
        onReload: () {
          setState(() => _open(_date(0)));
          _write();
        },
        say: _say,
      ),
    ));
  }

  /// Справа під пальцем. Серед паралельних вибирає найближчу доріжку.
  void _do(VoidCallback fn) => setState(fn);

  void _go(int shift) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _open(DateTime(day.year, day.month, day.day + shift)));
  }

  String _snapshot() => jsonEncode([plan.tasks, fact.tasks]);

  void _persist() {
    final s = _snapshot();
    if (s == saved) return;
    saved = s;
    store.days[Store.keyOf(day)] = [plan.copy(), fact.copy()];
    _write();
  }

  void _write() {
    if (store.save() || warned) return;
    warned = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _say('Не вдалося зберегти: браузер не дає доступу');
    });
  }

  // Кожна зміна на екрані одразу потрапляє у збереження.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _persist();
  }

  void _say(String text, {VoidCallback? undo, int seconds = 4}) {
    final sky = Sky.of(now);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        persist: false,
        backgroundColor: sky.ink,
        content: Text(text, style: ts(14, FontWeight.w600, sky.bg)),
        duration: Duration(seconds: seconds),
        action: undo == null
            ? null
            : SnackBarAction(
                label: 'Повернути',
                textColor: sky.bg,
                onPressed: () {
                  if (mounted) setState(undo);
                },
              ),
      ));
  }

  DragMode mode = DragMode.none;
  Task? draft;
  double lastMinute = 0; // де палець був щойно
  double raw = 0; // накопичене значення без прилипання
  int fixedEnd = 0;
  int anchor = 0;

  static int _readClock() {
    final t = DateTime.now();
    return t.hour * 60 + t.minute;
  }

  @override
  void initState() {
    super.initState();
    store.load();
    _open(_date(0));
    intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();
    ticker = Timer.periodic(const Duration(seconds: 10), (_) {
      final n = _readClock();
      final date = _date(0), turned = date != today;
      if (n == now && !turned) return;
      _remind(turned ? -1 : now, n);
      // Настала нова доба: якщо було відкрито сьогодні, переходимо на неї.
      final follow = turned && day == today;
      setState(() {
        now = n;
        today = date;
        if (follow) _open(_date(0));
      });
    });
  }

  @override
  void dispose() {
    ticker.cancel();
    intro.dispose();
    super.dispose();
  }

  // ── Жести ──

  void _panStart(Offset pos, DialGeometry g) {
    mode = DragMode.none;
    if (!g.onBand(pos)) return;

    final m = g.minuteAt(pos);
    lastMinute = m;
    final hit = _hit(pos, g);
    final s = selected;

    if (s != null) {
      final inside = identical(hit, s);
      final part = inside ? wrap(m.floor() - s.start) / s.dur : 0.0;
      final middle = inside && part > 0.3 && part < 0.7;
      if (!middle) {
        final r = g.mid;
        final dStart = (pos - g.pointAt(s.start, r)).distance;
        final dEnd = (pos - g.pointAt(s.end, r)).distance;
        if (math.min(dStart, dEnd) < 26) {
          mode = dStart < dEnd ? DragMode.resizeStart : DragMode.resizeEnd;
          raw = s.dur.toDouble();
          fixedEnd = s.end;
          return;
        }
      }
    }

    if (hit != null) {
      setState(() => selected = hit);
      mode = DragMode.move;
      raw = hit.start.toDouble();
      return;
    }

    mode = DragMode.create;
    draft = null;
    raw = 0;
    anchor = (m ~/ kStep) * kStep % kDay;
    setState(() => selected = null);
  }

  void _panUpdate(Offset pos, DialGeometry g) {
    if (mode == DragMode.none) return;
    final m = g.minuteAt(pos);
    final delta = (m - lastMinute + kDay / 2) % kDay - kDay / 2;
    lastMinute = m;

    if (mode == DragMode.create) {
      raw += delta;
      _updateDraft();
      return;
    }

    final t = selected;
    if (t == null) return;
    var start = t.start;
    var dur = t.dur;

    switch (mode) {
      case DragMode.move:
        raw += delta;
        start = wrap((raw / kStep).round() * kStep);
      case DragMode.resizeEnd:
        raw += delta;
        dur = _snapDuration(raw);
      case DragMode.resizeStart:
        raw -= delta;
        dur = _snapDuration(raw);
        start = wrap(fixedEnd - dur);
      case DragMode.create:
      case DragMode.none:
        break;
    }

    if (start != t.start || dur != t.dur) {
      HapticFeedback.selectionClick();
      setState(() {
        if (mode == DragMode.resizeStart) t.shift += wrap(t.start - start + 720) - 720;
        t.start = start;
        t.dur = dur;
      });
    }
  }

  int _snapDuration(double value) => ((value / kStep).round() * kStep)
      .clamp(kStep, kDay - kStep)
      .toInt();

  void _updateDraft() {
    if (draft == null && raw.abs() < kStep / 2) return;
    final int start;
    final int dur;
    if (raw >= 0) {
      dur = _snapDuration(raw);
      start = anchor;
    } else {
      final end = wrap(anchor + kStep);
      dur = _snapDuration(kStep - raw);
      start = wrap(end - dur);
    }

    final d = draft;
    if (d == null) {
      final color = kColors[cur.tasks.length % kColors.length];
      final t = Task('', start, dur, color, kIcons.first);
      setState(() {
        draft = t;
        selected = t;
        cur.tasks.add(t);
      });
      HapticFeedback.lightImpact();
    } else if (d.start != start || d.dur != dur) {
      HapticFeedback.selectionClick();
      setState(() {
        d.start = start;
        d.dur = dur;
      });
    }
  }

  void _panEnd() {
    final created = draft;
    draft = null;
    mode = DragMode.none;
    if (created != null) _edit(created, fresh: true);
  }

  void _tap(Offset pos, DialGeometry g) {
    final hit = g.onBand(pos) ? _hit(pos, g) : null;
    if (hit != null && identical(hit, selected)) {
      _edit(hit);
    } else {
      setState(() => selected = hit);
    }
  }

  // ── Дії ──

  Future<void> _edit(Task t, {bool fresh = false}) async {
    setState(() => selected = t);
    final remove = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TaskSheet(
        task: t,
        plan: cur,
        onPush: showFact || fresh ? null : (by) => _push(t, by),
        sky: Sky.of(now),
        onChanged: () {
          if (mounted) setState(() {});
        },
      ),
    );
    if (!mounted) return;
    final empty = t.title.trim().isEmpty;
    if (remove == true) {
      _remove(t);
    } else if (remove == null && fresh && empty) {
      // Панель змахнули, нічого не назвавши: справа не потрібна.
      setState(() {
        cur.tasks.remove(t);
        selected = null;
      });
    } else {
      setState(() {
        if (empty) t.title = 'Справа';
        selected = null;
      });
    }
  }

  void _addAt(int start, int room) {
    final t = Task('', start, math.min(room, 60),
        kColors[cur.tasks.length % kColors.length], kIcons.first);
    setState(() => cur.tasks.add(t));
    _edit(t, fresh: true);
  }

  void _addNext() {
    final from = isToday && !showFact ? now : 8 * 60;
    final free = cur.slot(from, 30) ?? cur.slot(from, kStep);
    // Немає вільного місця: ставимо паралельно з тим, що вже є.
    final start = free ?? wrap((from / kStep).ceil() * kStep);
    _addAt(start, free == null ? 60 : cur.roomAfter(null, start));
  }

  void _remove(Task t) {
    final layer = cur;
    setState(() {
      layer.tasks.remove(t);
      selected = null;
    });
    final name = t.title.trim().isEmpty ? 'Справу' : '«${t.title}»';
    _say('$name видалено', undo: () {
      layer.tasks.add(t);
    });
  }

  /// Справа затягнулася: подовжити її й посунути решту.
  void _push(Task t, int by) {
    final moved = plan.push(t, by);
    if (moved == null) {
      _say('До сну вже не вміщається. Скороти або видали якусь справу.');
      return;
    }
    final before = plan.copy();
    final layer = plan;
    setState(() {
      t.dur += by;
      moved.forEach((o, start) => o.start = start);
    });
    _say(
      moved.isEmpty
          ? '«${t.title}» до ${clock(t.end)}'
          : '«${t.title}» до ${clock(t.end)}, решту зсунуто',
      undo: () => layer.replaceWith(before),
    );
  }

  Future<void> _templates() async {
    final choice = await showModalBottomSheet<(String, bool)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TemplateSheet(store: store, sky: Sky.of(now)),
    );
    if (!mounted || choice == null) return;
    final (name, apply) = choice;
    if (apply) {
      final before = plan.copy();
      final layer = plan;
      setState(() {
        showFact = false;
        selected = null;
        layer.replaceWith(store.templates[name]!);
      });
      _say('План за шаблоном «$name»', undo: () => layer.replaceWith(before));
    } else {
      final before = store.templates[name]!;
      store.templates[name] = plan.copy();
      _write();
      _say('План дня збережено в «$name»', undo: () {
        store.templates[name] = before;
        _write();
      });
    }
  }

  /// Заповнює «Насправді» тим із плану, що вже мало відбутися.
  void _fillFact() {
    final done = <Task>[];
    for (final t in plan.tasks) {
      final c = t.copy();
      if (t.start + t.dur > kDay || t.start + t.dur <= cut) {
        done.add(c);
      } else if (t.start < cut) {
        final passed = ((cut - t.start) / kStep).round() * kStep;
        c.dur = math.max(kStep, math.min(passed, t.dur));
        done.add(c);
      }
    }
    setState(() => fact.replaceWith(done));
  }

  /// Назва → (зразок справи, хвилин за планом, хвилин насправді).
  List<(Task, int, int)> _compare() {
    final rows = <String, (Task, int, int)>{};
    void add(List<Task> tasks, int p, int f) {
      final seen = <String>{};
      for (final t in tasks) {
        if (!seen.add(t.name)) continue;
        final (sample, a, b) = rows[t.name] ?? (t, 0, 0);
        rows[t.name] = (sample, a + p, b + f);
      }
    }

    for (var m = 0; m < cut; m++) {
      add(plan.at(m), 1, 0);
      add(fact.at(m), 0, 1);
    }
    return rows.values.toList();
  }

  /// Частка запланованих хвилин, коли насправді робилося те саме.
  int? _match() {
    var planned = 0;
    var same = 0;
    for (var m = 0; m < cut; m++) {
      final names = {for (final t in fact.at(m)) t.name};
      for (final t in plan.at(m)) {
        planned++;
        if (names.contains(t.name)) same++;
      }
    }
    return planned == 0 ? null : (same * 100 / planned).round();
  }

  // ── Вигляд ──

  @override
  Widget build(BuildContext context) {
    MediaQuery.platformBrightnessOf(context);
    final sky = Sky.of(now);
    tint(context, heaven.top);
    return Theme(
      data: themeFor(sky),
      child: Scaffold(
        key: shell,
        backgroundColor: sky.bg,
        drawer: SideMenu(
          store: store,
          sky: sky,
          day: day,
          onDay: (d) => setState(() => _open(d)),
          onTemplates: _templates,
          onSettings: _settings,
        ),
        body: Stack(
          children: [
            HeavenView(heaven),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  if (box.maxWidth > box.maxHeight * 1.2) {
                    final side =
                        math.min(box.maxHeight - 24, box.maxWidth * 0.5);
                    return Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: _face(side.clamp(200.0, 480.0), sky),
                        ),
                        Expanded(
                          child: Column(children: [
                            _header(sky),
                            _bar(sky),
                            Expanded(
                              child:
                                  listOpen ? _list(sky) : const SizedBox(),
                            ),
                          ]),
                        ),
                      ],
                    );
                  }
                  return Column(children: [
                    _header(sky),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, area) => _portrait(area, sky),
                      ),
                    ),
                  ]);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Згорнутий список: велике коло посередині. Розгорнутий: коло меншає,
  /// піднімається, а під ним з'являється розклад.
  Widget _rows(Sky sky) {
    final tasks = cur.sorted;
    final rows = <Widget>[
      if (other.tasks.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Text(
            showFact
                ? 'Тонке кільце всередині показує план'
                : 'Тонке кільце всередині показує, як було насправді',
            style: ts(14, FontWeight.w500, sky.muted),
          ),
        ),
      if (showFact && tasks.isNotEmpty) _difference(sky),
      if (tasks.isEmpty) _empty(sky),
    ];
    if (tasks.isNotEmpty) {
      final items = <(int, Widget)>[
        for (final t in tasks) (t.start, _row(t, sky)),
        for (final (start, room) in cur.gaps) (start, _gap(start, room, sky)),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      rows.addAll([for (final (_, w) in items) w]);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      children: rows,
    );
  }

  Widget _empty(Sky sky) {
    final copy = showFact && plan.tasks.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(
            showFact
                ? 'Познач, як минув день: проведи пальцем по колу '
                    'або почни з плану й виправ відмінності.'
                : 'Уся доба вільна. Проведи пальцем по колу '
                    'або вибери шаблон.',
            textAlign: TextAlign.center,
            style: ts(15, FontWeight.w500, sky.muted),
          ),
          const SizedBox(height: 14),
          if (copy || !showFact)
            FilledButton(
              onPressed: copy ? _fillFact : _templates,
              style: FilledButton.styleFrom(
                backgroundColor: sky.ink,
                foregroundColor: sky.bg,
                minimumSize: const Size(180, 48),
                textStyle: ts(15, FontWeight.w700, sky.bg),
              ),
              child: Text(copy ? 'Заповнити з плану' : 'Вибрати шаблон'),
            ),
        ],
      ),
    );
  }

  /// Порівняння плану з реальністю за хвилини, що вже минули.
  Widget _difference(Sky sky) {
    final rows = _compare();
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: sky.track,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isToday
                ? 'Різниця з планом на ${clock(now)}'
                : 'Різниця з планом',
            style: ts(15, FontWeight.w700, sky.ink),
          ),
          const SizedBox(height: 8),
          for (final (t, p, f) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration:
                        BoxDecoration(color: t.color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title.isEmpty ? 'Нова справа' : t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(15, FontWeight.w600, sky.ink),
                        ),
                        Text(
                          p == 0
                              ? 'Не було в плані'
                              : 'План ${span(p)}, було ${span(f)}',
                          style: ts(13, FontWeight.w500, sky.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    f == p
                        ? 'як у плані'
                        : '${f > p ? '+' : '−'}${span((f - p).abs())}',
                    style: ts(14, FontWeight.w700,
                        f == p ? sky.muted : sky.ink),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(Task t, Sky sky) {
    final active = _active(t);
    final past = isToday && !showFact && !active && t.start < now;
    return Opacity(
      opacity: past ? 0.55 : 1,
      child: Material(
        color: active ? sky.track : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          InkWell(
            onTap: () => _edit(t),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: t.color,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(t.icon, size: 21, color: kOnTask),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title.isEmpty ? 'Нова справа' : t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(16, FontWeight.w700, sky.ink),
                        ),
                        Text(
                          '${clock(t.start)} – ${clock(t.end)}'
                        '${cur.clash(t).isEmpty ? '' : ', паралельно'}',
                          style: ts(14, FontWeight.w500, sky.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    active && !showFact
                        ? 'ще ${span(wrap(t.end - now))}'
                        : span(t.dur),
                    style: ts(14, FontWeight.w600, active ? sky.ink : sky.muted),
                  ),
                ],
              ),
            ),
          ),
          // Вечірній сон ще не затягнувся: кнопки з'являться вранці.
          if (active && !showFact && !(t.isSleep && now > 720))
            _overrun(t, sky),
        ]),
      ),
    );
  }

  /// «Затягнулося»: одним дотиком подовжити поточну справу.
  Widget _overrun(Task t, Sky sky) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Row(children: [
          for (final by in const [15, 30, 60]) ...[
            if (by > 15) const SizedBox(width: 8),
            Expanded(
              child: TextButton(
                onPressed: () => _push(t, by),
                style: TextButton.styleFrom(
                  backgroundColor: sky.surface,
                  foregroundColor: sky.ink,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                  textStyle: ts(14, FontWeight.w700, sky.ink),
                ),
                child: Text('Ще ${span(by)}'),
              ),
            ),
          ],
        ]),
      );

  /// Вільне вікно між справами: торкнися, щоб заповнити.
  Widget _gap(int start, int room, Sky sky) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _addAt(start, room),
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              SizedBox(
                width: 66,
                child: Icon(Icons.add_rounded, size: 20, color: sky.muted),
              ),
              const SizedBox(width: 2),
              Text('Вільно ${span(room)}',
                  style: ts(14, FontWeight.w500, sky.muted)),
            ],
          ),
        ),
      );
}

// ─────────────────────── Геометрія ───────────────────────

/// Розкладає паралельні справи по доріжках: справа → (доріжка, усього).
class TemplateSheet extends StatelessWidget {
  const TemplateSheet({super.key, required this.store, required this.sky});

  final Store store;
  final Sky sky;

  static String _count(int n) {
    final word = n % 10 == 1 && n % 100 != 11
        ? 'справа'
        : n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14)
            ? 'справи'
            : 'справ';
    return '$n $word';
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: themeFor(sky),
      child: Material(
        color: sky.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Шаблони днів',
                    style: ts(22, FontWeight.w800, sky.ink, spacing: -0.4)),
                const SizedBox(height: 4),
                Text(
                  'Кожен новий день починається з «Буднього» або «Вихідного».',
                  style: ts(14, FontWeight.w500, sky.muted),
                ),
                const SizedBox(height: 16),
                for (final name in kTemplates) _card(context, name),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, String name) {
    final tasks = store.templates[name] ?? [];
    final style = ts(14, FontWeight.w700, sky.ink);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        color: sky.track.withAlpha(150),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          CustomPaint(
            size: const Size.square(64),
            painter: MiniDial(tasks, sky),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: ts(17, FontWeight.w700, sky.ink)),
                Text(
                  tasks.isEmpty
                      ? 'Порожній'
                      : '${_count(tasks.length)}, '
                          'вільно ${span(DayPlan(tasks).free)}',
                  style: ts(14, FontWeight.w500, sky.muted),
                ),
                Wrap(
                  children: [
                    if (tasks.isNotEmpty)
                      TextButton(
                        onPressed: () =>
                            Navigator.of(context).pop((name, true)),
                        style: TextButton.styleFrom(
                          foregroundColor: sky.ink,
                          padding: const EdgeInsets.only(right: 18),
                          textStyle: style,
                        ),
                        child: const Text('Застосувати'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop((name, false)),
                      style: TextButton.styleFrom(
                        foregroundColor: sky.muted,
                        padding: const EdgeInsets.only(right: 8),
                        textStyle: style,
                      ),
                      child: const Text('Записати цей день'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MiniDial extends CustomPainter {
  MiniDial(this.tasks, this.sky);

  final List<Task> tasks;
  final Sky sky;

  @override
  void paint(Canvas canvas, Size size) {
    final g = DialGeometry(size.width);
    final r = size.width / 2 - 6;
    paintThin(canvas, g, tasks, r, 10, sky.track, 0.05);
  }

  @override
  bool shouldRepaint(MiniDial oldDelegate) => true;
}

/// Тонке кільце справ без значків.
void paintThin(Canvas canvas, DialGeometry g, List<Task> tasks, double radius,
    double width, Color track, double gap) {
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = track;
  canvas.drawCircle(g.center, radius, paint);
  final rect = Rect.fromCircle(center: g.center, radius: radius);
  // Коротші справи поверх довших, щоб паралельні було видно.
  final order = [...tasks]..sort((a, b) => b.dur.compareTo(a.dur));
  for (final t in order) {
    final sweep = t.dur / kDay * 2 * math.pi;
    final space = math.min(gap, sweep / 3);
    paint.color = t.color;
    canvas.drawArc(
        rect, g.angleOf(t.start) + space / 2, sweep - space, false, paint);
  }
}

// ────────────────────── Бокове меню ──────────────────────

const List<String> kMonths = [
  'Січень',
  'Лютий',
  'Березень',
  'Квітень',
  'Травень',
  'Червень',
  'Липень',
  'Серпень',
  'Вересень',
  'Жовтень',
  'Листопад',
  'Грудень',
];

/// Календар, де кожен записаний день має власне маленьке коло, і пункти меню.
class SideMenu extends StatefulWidget {
  const SideMenu({
    super.key,
    required this.store,
    required this.sky,
    required this.day,
    required this.onDay,
    required this.onTemplates,
    required this.onSettings,
  });

  final Store store;
  final Sky sky;
  final DateTime day;
  final void Function(DateTime day) onDay;
  final VoidCallback onTemplates;
  final VoidCallback onSettings;

  @override
  State<SideMenu> createState() => _SideMenuState();
}

class _SideMenuState extends State<SideMenu> {
  late DateTime month = DateTime(widget.day.year, widget.day.month);

  Sky get sky => widget.sky;

  void _leave(VoidCallback then) {
    Navigator.of(context).pop();
    then();
  }

  @override
  Widget build(BuildContext context) {
    final t = DateTime.now();
    final today = DateTime(t.year, t.month, t.day);
    return Drawer(
      width: math.min(330.0, MediaQuery.of(context).size.width * 0.88),
      backgroundColor: sky.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text('Doba',
                              style: disp(24, sky.ink)),
                        ),
                        const SizedBox(height: 14),
                        _monthBar(),
                        _weekdays(),
                        for (var week = 0; week < 6; week++)
                          _week(week, today),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Column(children: [
                        _item(Icons.today_rounded, 'Сьогодні',
                            () => _leave(() => widget.onDay(today))),
                        _item(Icons.layers_rounded, 'Шаблони днів',
                            () => _leave(widget.onTemplates)),
                        _item(Icons.settings_rounded, 'Налаштування',
                            () => _leave(widget.onSettings)),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _monthBar() => Row(
        children: [
          const SizedBox(width: 8),
          Expanded(
            child: Text('${kMonths[month.month - 1]} ${month.year}',
                style: ts(16, FontWeight.w700, sky.ink)),
          ),
          for (final (label, icon, by) in [
            ('Попередній місяць', Icons.chevron_left_rounded, -1),
            ('Наступний місяць', Icons.chevron_right_rounded, 1),
          ])
            IconButton(
              tooltip: label,
              color: sky.ink,
              icon: Icon(icon, size: 24),
              onPressed: () => setState(
                  () => month = DateTime(month.year, month.month + by)),
            ),
        ],
      );

  Widget _weekdays() => Row(children: [
        for (final name in const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Нд'])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(name,
                  textAlign: TextAlign.center,
                  style: ts(13, FontWeight.w600, sky.muted)),
            ),
          ),
      ]);

  Widget _week(int week, DateTime today) {
    final first = 1 - (month.weekday - 1) + week * 7;
    final last = DateTime(month.year, month.month + 1, 0).day;
    if (first > last) return const SizedBox.shrink();
    return Row(children: [
      for (var d = first; d < first + 7; d++)
        Expanded(
          child: d < 1 || d > last
              ? const SizedBox(height: 42)
              : _cell(DateTime(month.year, month.month, d), today),
        ),
    ]);
  }

  Widget _cell(DateTime date, DateTime today) {
    final layers = widget.store.days[Store.keyOf(date)];
    final tasks = layers == null || layers.length < 2
        ? const <Task>[]
        : layers[1].isNotEmpty
            ? layers[1]
            : layers[0];
    final chosen = date == widget.day;
    final isToday = date == today;
    return Semantics(
      selected: chosen,
      child: InkResponse(
        radius: 24,
        onTap: () => _leave(() => widget.onDay(date)),
        child: SizedBox(
          height: 42,
          child: Center(
            child: CustomPaint(
              painter: DayDot(tasks, sky, chosen),
              child: SizedBox(
                width: 38,
                height: 38,
                child: Center(
                  child: Text(
                    '${date.day}',
                    style: ts(
                      13,
                      isToday ? FontWeight.w800 : FontWeight.w600,
                      chosen
                          ? sky.surface
                          : isToday || tasks.isNotEmpty
                              ? sky.ink
                              : sky.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(IconData icon, String label, VoidCallback onTap) => Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 50,
            child: Row(children: [
              const SizedBox(width: 10),
              Icon(icon, size: 22, color: sky.ink),
              const SizedBox(width: 14),
              Text(label, style: ts(16, FontWeight.w600, sky.ink)),
            ]),
          ),
        ),
      );
}

/// Число в календарі з колом того дня навколо.
class DayDot extends CustomPainter {
  DayDot(this.tasks, this.sky, this.chosen);

  final List<Task> tasks;
  final Sky sky;
  final bool chosen;

  @override
  void paint(Canvas canvas, Size size) {
    final g = DialGeometry(size.width);
    if (chosen) {
      canvas.drawCircle(g.center, 13, Paint()..color = sky.ink);
    }
    if (tasks.isNotEmpty) paintThin(canvas, g, tasks, 17, 3, sky.track, 0.12);
  }

  @override
  bool shouldRepaint(DayDot oldDelegate) => true;
}

// ───────────────────── Налаштування ─────────────────────

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.store,
    required this.onChanged,
    required this.onReload,
    required this.say,
  });

  final Store store;

  /// Змінено налаштування: зберегти й перемалювати головний екран.
  final VoidCallback onChanged;

  /// Замінено всі дані: відкрити сьогоднішній день заново.
  final VoidCallback onReload;
  final void Function(String text) say;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Sky get sky {
    final t = DateTime.now();
    return Sky.of(t.hour * 60 + t.minute);
  }

  void _set(VoidCallback fn) {
    setState(fn);
    widget.onChanged();
  }

  Future<void> _copy() async {
    final text = widget.store.export();
    try {
      await Clipboard.setData(ClipboardData(text: text));
      widget.say('Копію збережено в буфер. Встав її в нотатки.');
    } catch (_) {
      if (!mounted) return;
      await _dialog(
        'Резервна копія',
        SelectableText(text, style: ts(13, FontWeight.w500, sky.ink)),
        null,
      );
    }
  }

  Future<void> _restore() async {
    final field = TextEditingController();
    final ok = await _dialog(
      'Відновити з копії',
      TextField(
        controller: field,
        maxLines: 5,
        style: ts(14, FontWeight.w500, sky.ink),
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          hintText: 'Встав сюди скопійований текст',
          hintStyle: ts(14, FontWeight.w500, sky.muted),
        ),
      ),
      'Відновити',
    );
    if (ok != true || !mounted) return;
    if (widget.store.restore(field.text)) {
      setState(() {});
      widget.onReload();
      widget.say('Дані відновлено');
    } else {
      widget.say('Це не схоже на копію Doba. Дані не змінено.');
    }
  }

  Future<void> _erase() async {
    final ok = await _dialog(
      'Стерти всі дані?',
      Text('Зникнуть усі дні, шаблони й налаштування. Скасувати це не можна.',
          style: ts(15, FontWeight.w500, sky.ink)),
      'Стерти',
    );
    if (ok != true || !mounted) return;
    widget.store.reset();
    setState(() {});
    widget.onReload();
    widget.say('Дані стерто');
  }

  Future<bool?> _dialog(String title, Widget body, String? action) =>
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: sky.surface,
          title: Text(title, style: ts(20, FontWeight.w800, sky.ink)),
          content: SingleChildScrollView(child: body),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(action == null ? 'Закрити' : 'Скасувати',
                  style: ts(15, FontWeight.w600, sky.muted)),
            ),
            if (action != null)
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(action, style: ts(15, FontWeight.w700, sky.ink)),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Підписка на зміну теми телефона.
    MediaQuery.platformBrightnessOf(context);
    tint(context, sky.bg);
    return Theme(
      data: themeFor(sky),
      child: Scaffold(
        backgroundColor: sky.bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  Row(children: [
                    IconButton(
                      tooltip: 'Назад',
                      color: sky.ink,
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 6),
                    Text('Налаштування',
                        style: disp(24, sky.ink)),
                  ]),
                  const SizedBox(height: 12),
                  _themeCard(),
                  _card('Нагадування', [
                    _toggle('Перед справою', prefs.remind,
                        (v) => prefs.remind = v),
                    if (prefs.remind)
                      _choices({
                        0: 'Вчасно',
                        5: 'За 5 хв',
                        10: 'За 10 хв',
                        15: 'За 15 хв',
                      }, prefs.lead, (v) => prefs.lead = v),
                    _toggle('О 21:30 порівняти день із планом', prefs.evening,
                        (v) => prefs.evening = v),
                    _note('Нагадування з\'являються, поки додаток відкритий. '
                        'Системні сповіщення будуть у версії, встановленій '
                        'на телефон.'),
                  ]),
                  _card('Крок часу', [
                    _choices({5: '5 хв', 10: '10 хв', 15: '15 хв'}, prefs.step,
                        (v) => prefs.step = v),
                    _note('Наскільки точно справи прилипають до часу.'),
                  ]),
                  _card('Дані', [
                    _action(Icons.copy_rounded, 'Скопіювати резервну копію',
                        _copy),
                    _action(Icons.restore_rounded, 'Відновити з копії',
                        _restore),
                    _action(Icons.delete_outline_rounded, 'Стерти всі дані',
                        _erase),
                    _note('Дні зберігаються лише в цьому браузері.'),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _themeCard() => _card('Тема', [
        _toggle('Автоматично', prefs.theme == 'auto',
            (v) => prefs.theme = v ? 'auto' : _shown),
        Text(
          prefs.theme == 'auto'
              ? 'Вдень світла, після заходу сонця темна'
              : 'Завжди ${_shown == 'light' ? 'світла' : 'темна'}',
          style: ts(13, FontWeight.w500, sky.muted),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: sky.track,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(
            children: [
              Expanded(
                child:
                    _themeIcon('Світла тема', Icons.light_mode_rounded, 'light'),
              ),
              Expanded(
                child: _themeIcon('Темна тема', Icons.dark_mode_rounded, 'dark'),
              ),
            ],
          ),
        ),
      ]);

  /// Яка тема на екрані просто зараз.
  String get _shown => sky.brightness == Brightness.light ? 'light' : 'dark';

  /// Вибрана вручну тема зафарбована повністю, а поточна автоматична лише злегка.
  Widget _themeIcon(String label, IconData icon, String value) {
    final on = prefs.theme == value;
    final live = prefs.theme == 'auto' && _shown == value;
    return Semantics(
      selected: on || live,
      child: IconButton(
        tooltip: label,
        onPressed: () => _set(() => prefs.theme = value),
        style: IconButton.styleFrom(
          backgroundColor: on
              ? sky.ink
              : live
                  ? sky.surface
                  : Colors.transparent,
          foregroundColor: on
              ? sky.bg
              : live
                  ? sky.ink
                  : sky.muted,
          fixedSize: const Size.fromHeight(44),
        ),
        icon: Icon(icon, size: 22),
      ),
    );
  }

  Widget _card(String title, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        decoration: BoxDecoration(
          color: sky.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: ts(17, FontWeight.w700, sky.ink)),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(text, style: ts(13, FontWeight.w500, sky.muted)),
      );

  Widget _choices<T>(
          Map<T, String> options, T value, void Function(T v) apply) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(:key, value: label) in options.entries)
              Semantics(
                selected: key == value,
                child: Material(
                  color: key == value ? sky.ink : sky.track,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _set(() => apply(key)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Text(
                        label,
                        style: ts(14, FontWeight.w600,
                            key == value ? sky.bg : sky.ink),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _toggle(String label, bool value, void Function(bool v) apply) =>
      MergeSemantics(
        child: Row(children: [
          Expanded(
            child: Text(label, style: ts(15, FontWeight.w500, sky.ink)),
          ),
          Switch(
            value: value,
            activeThumbColor: sky.surface,
            activeTrackColor: sky.ink,
            onChanged: (v) => _set(() => apply(v)),
          ),
        ]),
      );

  Widget _action(IconData icon, String label, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 48,
          child: Row(children: [
            Icon(icon, size: 21, color: sky.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: ts(15, FontWeight.w600, sky.ink)),
            ),
          ]),
        ),
      );
}

// ─────────────────────── Редагування ───────────────────────

class TaskSheet extends StatefulWidget {
  const TaskSheet({
    super.key,
    required this.task,
    required this.plan,
    required this.sky,
    required this.onChanged,
    this.onPush,
  });

  final Task task;
  final DayPlan plan;
  final Sky sky;
  final VoidCallback onChanged;

  /// Подовжити справу й зсунути решту. Немає для нових справ і для факту.
  final void Function(int by)? onPush;

  @override
  State<TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<TaskSheet> {
  late final TextEditingController name =
      TextEditingController(text: widget.task.title);

  Task get t => widget.task;
  Sky get sky => widget.sky;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void _change(VoidCallback fn) {
    setState(fn);
    widget.onChanged();
  }

  bool _canStretch(int by) => t.dur + by >= kStep && t.dur + by < kDay;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: themeFor(sky),
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Material(
          color: sky.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: t.color,
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Icon(t.icon, size: 26, color: kOnTask),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: name,
                          textCapitalization: TextCapitalization.sentences,
                          style: ts(22, FontWeight.w800, sky.ink),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: 'Назва справи',
                            hintStyle: ts(22, FontWeight.w800, sky.muted),
                          ),
                          onChanged: (v) => _change(() => t.title = v),
                          onSubmitted: (_) => Navigator.of(context).pop(false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (title, icon, color) in kKinds)
                        _kind(title, icon, color),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                    decoration: BoxDecoration(
                      color: sky.track.withAlpha(150),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(children: [
                      _stepper(
                        label: 'Початок',
                        value: clock(t.start),
                        can: (_) => true,
                        apply: (by) => t.start = wrap(t.start + by),
                      ),
                      _stepper(
                        label: 'Тривалість',
                        value: span(t.dur),
                        can: _canStretch,
                        apply: (by) => t.dur += by,
                      ),
                    ]),
                  ),
                  if (widget.plan.clash(t) case final other
                      when other.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'Паралельно: ${[
                          for (final o in other)
                            o.title.isEmpty ? 'Нова справа' : o.title,
                        ].join(', ')}',
                        style: ts(14, FontWeight.w500, sky.muted),
                      ),
                    ),
                  if (widget.onPush != null) _pushRow(),
                  const SizedBox(height: 12),
                  Wrap(children: [
                    for (var i = 0; i < kColors.length; i++)
                      _swatch(kColors[i], i + 1),
                  ]),
                  Wrap(children: [
                    for (var i = 0; i < kIcons.length; i++)
                      _iconChoice(kIcons[i], i + 1),
                  ]),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        style: TextButton.styleFrom(
                          foregroundColor: sky.muted,
                          minimumSize: const Size(100, 52),
                          textStyle: ts(16, FontWeight.w600, sky.muted),
                        ),
                        child: const Text('Видалити'),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          style: FilledButton.styleFrom(
                            backgroundColor: sky.ink,
                            foregroundColor: sky.surface,
                            minimumSize: const Size(0, 52),
                            textStyle: ts(16, FontWeight.w700, sky.surface),
                          ),
                          child: const Text('Готово'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Подовжити справу, посунувши все, що після неї.
  Widget _pushRow() => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(children: [
          Expanded(
            child: Text('Подовжити й зсунути решту',
                style: ts(14, FontWeight.w500, sky.muted)),
          ),
          for (final by in const [15, 30, 60])
            TextButton(
              onPressed: widget.plan.push(t, by) == null
                  ? null
                  : () {
                      Navigator.of(context).pop(false);
                      widget.onPush!(by);
                    },
              style: TextButton.styleFrom(
                foregroundColor: sky.ink,
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                textStyle: ts(14, FontWeight.w700, sky.ink),
              ),
              child: Text(by == 60 ? '+1 год' : '+$by хв'),
            ),
        ]),
      );

  Widget _kind(String title, IconData icon, Color color) {
    final on = t.title == title;
    return Material(
      color: on ? color : sky.track,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _change(() {
          name.text = title;
          t.title = title;
          t.icon = icon;
          t.color = color;
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          child: Text(
            title,
            style: ts(14, FontWeight.w600, on ? kOnTask : sky.ink),
          ),
        ),
      ),
    );
  }

  Widget _iconChoice(IconData icon, int number) {
    final on = t.icon == icon;
    return Semantics(
      button: true,
      selected: on,
      label: 'Значок $number',
      child: InkResponse(
        radius: 24,
        onTap: () => _change(() => t.icon = icon),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: on ? sky.track : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, size: 22, color: on ? sky.ink : sky.muted),
        ),
      ),
    );
  }

  Widget _stepper({
    required String label,
    required String value,
    required bool Function(int by) can,
    required void Function(int by) apply,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: ts(15, FontWeight.w500, sky.muted)),
        ),
        IconButton(
          tooltip: '$label: на $kStep хвилин менше',
          icon: const Icon(Icons.remove),
          onPressed: can(-kStep) ? () => _change(() => apply(-kStep)) : null,
        ),
        SizedBox(
          width: 116,
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: ts(16, FontWeight.w700, sky.ink),
          ),
        ),
        IconButton(
          tooltip: '$label: на $kStep хвилин більше',
          icon: const Icon(Icons.add),
          onPressed: can(kStep) ? () => _change(() => apply(kStep)) : null,
        ),
      ],
    );
  }

  Widget _swatch(Color color, int number) {
    final on = t.color == color;
    return Semantics(
      button: true,
      selected: on,
      label: 'Колір $number',
      child: InkResponse(
        radius: 24,
        onTap: () => _change(() => t.color = color),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: on
                  ? const Icon(Icons.check, size: 18, color: kOnTask)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}


const List<Color> kColors = [Color(0xFF5F86C4), Color(0xFFCF5F47), Color(0xFFE0A93F), Color(0xFF57A377), Color(0xFF8FA6B5), Color(0xFF9A78AB), Color(0xFFE39A63)];
const List<(String, IconData, Color)> kKinds = [
  ('Сон', Icons.bedtime_rounded, Color(0xFF5F86C4)),
  ('Робота', Icons.work_rounded, Color(0xFF8FA6B5)),
  ('Їжа', Icons.restaurant_rounded, Color(0xFFE0A93F)),
  ('Спорт', Icons.fitness_center_rounded, Color(0xFFCF5F47)),
  ('Прогулянка', Icons.directions_walk_rounded, Color(0xFF57A377)),
  ('Навчання', Icons.menu_book_rounded, Color(0xFF9A78AB)),
  ('Відпочинок', Icons.weekend_rounded, Color(0xFFE39A63)),
];

Color _c(int v) => Color(0xFF000000 | v);
Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
double _unit(num v) => v.clamp(0, 1).toDouble();
double _rnd(num s) {
  final x = math.sin(s * 127.1 + 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

/// Схід і захід сонця у хвилинах доби (широта Києва).
(double, double) sunTimes(DateTime d) {
  const rad = math.pi / 180;
  final n = d.difference(DateTime(d.year)).inDays + 1;
  final dec = -23.44 * rad * math.cos(2 * math.pi / 365 * (n + 10));
  final b = 2 * math.pi * (n - 81) / 364;
  final eot = 9.87 * math.sin(2 * b) - 7.53 * math.cos(b) - 1.5 * math.sin(b);
  final off = d.timeZoneOffset.inMinutes / 60;
  final lon = (off * 15 - 30.5).abs() > 25 ? off * 15 : 30.5;
  const lat = 50.45 * rad;
  final h = math.acos(((math.sin(-0.833 * rad) - math.sin(lat) * math.sin(dec)) / (math.cos(lat) * math.cos(dec))).clamp(-1.0, 1.0)) / rad * 4;
  final noon = 720 + off * 60 - 4 * lon - eot;
  return (noon - h, noon + h);
}

/// Небо над планетою: змінюється разом із часом.
class Heaven {
  Heaven(this.top, this.bottom, this.stars, this.day, this.dawn, this.dusk);
  final Color top;
  final Color bottom;
  final double stars;
  final bool day;
  final double dawn;
  final double dusk;

  factory Heaven.of(int now) {
    final (dawn, dusk) = sunTimes(DateTime.now());
    final m = switch (prefs.theme) { 'light' => 720.0, 'dark' => 60.0, _ => now.toDouble() };
    final keys = [
      (0.0, 0x081722, 0x103040), (dawn - 75, 0x0b1f30, 0x1c4354), (dawn - 15, 0x2b4a6b, 0xe39a7c), (dawn + 30, 0x6fa3c4, 0xf6cfa4),
      (dawn + 100, 0x7fbbd6, 0xd8ebe6), (dusk - 110, 0x7bb6d2, 0xdcebe1), (dusk - 35, 0x5d8db0, 0xf3c08e), (dusk + 15, 0x2a4160, 0xe0755a),
      (dusk + 75, 0x0f2436, 0x2f4a5e), (dusk + 150, 0x081722, 0x103040), (1441.0, 0x081722, 0x103040),
    ];
    var i = 0;
    while (i < keys.length - 2 && keys[i + 1].$1 <= m) {
      i++;
    }
    final (a, b) = (keys[i], keys[i + 1]);
    final t = _unit((m - a.$1) / (b.$1 - a.$1));
    final dark = m < dawn ? dawn - m : m - dusk;
    return Heaven(_mix(_c(a.$2), _c(b.$2), t), _mix(_c(a.$3), _c(b.$3), t), m > dawn && m < dusk ? 0 : _unit(dark / 80), m > dawn - 5 && m < dusk + 5, dawn, dusk);
  }

  static Color _ink(Color c) => .299 * c.r + .587 * c.g + .114 * c.b > .53 ? _c(0x12293a) : _c(0xeef3ee);
  Color get inkTop => _ink(top);
  Color get inkBottom => _ink(bottom);
}

class Sky {
  const Sky(this.bg, this.surface, this.track, this.ink, this.muted, this.brightness);
  final Color bg;
  final Color surface;
  final Color track;
  final Color ink;
  final Color muted;
  final Brightness brightness;
  static const day = Sky(Color(0xFFDDEBE8), Color(0xFFFBFAF4), Color(0xFFE1E9E2), Color(0xFF12293A), Color(0xFF50626C), Brightness.light);
  static const night = Sky(Color(0xFF0B1D2A), Color(0xFF12303F), Color(0xFF1F4354), Color(0xFFEEF3EE), Color(0xFFA7BBC1), Brightness.dark);
  static Sky of(int minute) => Heaven.of(minute).day ? day : night;
}

TextStyle ts(double size, FontWeight weight, Color color, {double? spacing}) => TextStyle(
    fontFamily: 'Golos Text', fontSize: size, fontWeight: weight, color: color, letterSpacing: spacing, fontFeatures: const [FontFeature.tabularFigures()]);
TextStyle disp(double size, Color color) => TextStyle(fontFamily: 'Unbounded', fontSize: size, fontWeight: FontWeight.w500, color: color, letterSpacing: -0.4);

class HeavenView extends StatelessWidget {
  const HeavenView(this.heaven, {super.key});
  final Heaven heaven;
  @override
  Widget build(BuildContext context) => Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _HeavenPainter(heaven))));
}

class _HeavenPainter extends CustomPainter {
  _HeavenPainter(this.h);
  final Heaven h;
  @override
  void paint(Canvas canvas, Size s) {
    final warm = _unit(((h.bottom.r - h.bottom.b) * 255 - 20) / 90);
    canvas.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
            h.top, _mix(_mix(h.top, h.bottom, .5), _c(0xf6beba), warm * .5), h.bottom, _mix(h.bottom, h.top, .25),
          ], stops: const [0, .42, .78, 1]).createShader(Offset.zero & s));
    if (h.stars <= 0) return;
    for (var i = 0; i < 120; i++) {
      final y = _rnd(i + 9);
      canvas.drawCircle(Offset(_rnd(i) * s.width, y * s.height), .5 + _rnd(i + 80) * .9,
          Paint()..color = _c(0xebf2f0).withValues(alpha: h.stars * (.25 + _rnd(i + 40) * .65) * (1 - y * .55)));
    }
  }

  @override
  bool shouldRepaint(_HeavenPainter o) => o.h.top != h.top || o.h.bottom != h.bottom || o.h.stars != h.stars;
}

/// Геометрія планети. Усі розміри задано для ширини 390.
const double kR = 131, kSoil = 24, kOrbit = 181;

class DialGeometry {
  DialGeometry(this.size);
  final double size;
  double get k => size / 390;
  Offset get center => Offset(size / 2, size / 2);
  double get mid => (kR - 6) * k;
  double get inner => (kR - kSoil) * k;
  double angleOf(num minute) => minute / kDay * 2 * math.pi - math.pi / 2;
  double minuteAt(Offset p) {
    final v = p - center;
    return (math.atan2(v.dy, v.dx) + math.pi / 2) / (2 * math.pi) * kDay % kDay;
  }

  Offset pointAt(num minute, [double? radius]) => center + Offset.fromDirection(angleOf(minute), radius ?? mid);
  bool onBand(Offset p) {
    final d = (p - center).distance / k;
    return d > kR - kSoil - 10 && d < kR + 36;
  }
}

enum World { sleep, meal, walk, rest, work, sport, study, shop, road, love, other }

World worldOf(Task t) => const {
      1: World.sleep, 2: World.work, 3: World.meal, 4: World.sport, 5: World.walk, 6: World.study,
      7: World.rest, 8: World.meal, 9: World.shop, 10: World.road, 11: World.love,
    }[kIcons.indexOf(t.icon)] ?? World.other;

/// Світ справи: колір ґрунту, колір краю, висота і хвилястість.
const Map<World, (int, int, double, double)> kLands = {
  World.sleep: (0x3d5f91, 0xa9c3e2, 8, 2), World.meal: (0xf6efe0, 0xfff6e4, 4, 0), World.walk: (0x57a377, 0xa6d79b, 7, 2),
  World.rest: (0xd2694c, 0xf6c58f, 7, 2.2), World.work: (0xc9b48c, 0xdfe4e4, 3, 0), World.sport: (0xcf6a4a, 0xeef2f2, 4, .6),
  World.study: (0x8a6b9a, 0xf3e8cf, 4, 0), World.shop: (0xb9cfc4, 0xfff6e4, 3, 0), World.road: (0x6d8f7b, 0xcfe0cf, 4, 1),
  World.love: (0xd98fa0, 0xffdbe0, 7, 2), World.other: (0, 0, 6, 1.6),
};

class PlanetPainter extends CustomPainter {
  PlanetPainter({required this.g, required this.tasks, required this.thin, required this.selected, required this.now, required this.heaven, required this.grow});
  final DialGeometry g;
  final List<Task> tasks;
  final List<Task> thin;
  final Task? selected;
  final int? now;
  final Heaven heaven;
  final double grow;
  late Canvas c;
  bool get night => !heaven.day;

  static const _white = Color(0xFFFFFFFF);
  double a(num m) => m / kDay * 2 * math.pi - math.pi / 2;
  Offset at(num m, [double h = 0]) => Offset.fromDirection(a(m), kR + h);
  Paint fill(Color v) => Paint()..color = v;
  Paint line(Color v, double w, [StrokeCap cap = StrokeCap.round]) => Paint()
    ..color = v
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = cap
    ..strokeJoin = StrokeJoin.round;
  void dot(Color v, double x, double y, double r) => c.drawCircle(Offset(x, y), r, fill(v));
  void box(Color v, double x, double y, double w, double h, [double r = 0]) => c.drawRRect(RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(r)), fill(v));
  void poly(Color v, List<double> p) => c.drawPath(Path()..addPolygon([for (var i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1])], true), fill(v));
  void lines(Color v, double w, List<double> p) {
    for (var i = 0; i < p.length; i += 4) {
      c.drawLine(Offset(p[i], p[i + 1]), Offset(p[i + 2], p[i + 3]), line(v, w));
    }
  }

  void glow(double x, double y, double r, Color v, double o) => c.drawCircle(Offset(x, y), r,
      Paint()..shader = RadialGradient(colors: [v.withValues(alpha: o), v.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: Offset(x, y), radius: r)));
  void stand(double m, double h, double s, VoidCallback f) {
    final p = at(m, h);
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(a(m) + math.pi / 2);
    c.scale(s);
    f();
    c.restore();
  }

  void ring(double from, double to, double Function(double m) h, double w, Color v, [StrokeCap cap = StrokeCap.butt]) {
    final p = Path();
    for (var i = 0; i <= 40; i++) {
      final m = from + (to - from) * i / 40;
      final o = at(m, h(m));
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    c.drawPath(p, line(v, w, cap));
  }

  void cell(double m0, double m1, double h0, double h1, Color v) =>
      c.drawPath(Path()..addPolygon([at(m0, h0), at(m0, h1), at((m0 + m1) / 2, h1), at(m1, h1), at(m1, h0)], true), fill(v));

  // Висота рельєфу; довша з паралельних справ підіймається за коротшою.
  double height(Task t, double m) {
    final (_, _, h, w) = kLands[worldOf(t)]!;
    final e = math.min(m - t.start, t.start + t.dur - m);
    var lift = 0.0;
    for (final q in tasks) {
      if (identical(q, t) || !q.meets(t) || q.dur > t.dur || q.dur == t.dur && tasks.indexOf(q) < tasks.indexOf(t)) continue;
      var d = (m - q.start) % kDay;
      if (d > q.dur + (kDay - q.dur) / 2) d -= kDay;
      lift = math.max(lift, _unit((math.min(d, q.dur - d) + 16) / 16));
    }
    return math.sin(_unit(e / 14) * math.pi / 2) * (h + w * math.sin((m - t.start - t.shift) / 27) + lift * 13);
  }

  // Предмети стоять на власній сітці справи: при розтягуванні нові виростають, старі не стрибають.
  void each(Task t, double step, double pad, double hero, void Function(int k, double m, double z) f) {
    final from = t.start.toDouble(), to = from + t.dur, mid = from + t.dur / 2, base = from + t.shift;
    for (var k = ((from - base) / step).ceil(); base + k * step < to; k++) {
      final m = base + k * step;
      final q = _unit((math.min(m - from, to - m) - pad) / 12) * (hero > 0 ? _unit(((m - mid).abs() - hero) / 9) : 1);
      if (q > .02) f(k + 200, m, q * (2 - q));
    }
  }

  void steam(double x, double y) {
    for (final d in const [-3.0, 2.0]) {
      c.drawPath(Path()..moveTo(x + d, y)..cubicTo(x + d + 3, y - 3, x + d - 3, y - 5, x + d + 1, y - 9), line(_white.withValues(alpha: .75), 1.3));
    }
  }

  void fir(Color v, double h) {
    box(_c(0x5b4636), -.9, -3, 1.8, 5);
    poly(v, [-h * .3, -2, 0, -h * .62, h * .3, -2]);
    poly(v, [-h * .24, -h * .36, 0, -h, h * .24, -h * .36]);
  }

  void tree(Color v, double h) {
    box(_c(0x5b4636), -.9, -h * .5, 1.8, h * .5 + 2);
    dot(v, 0, -h * .68, h * .33);
  }

  void sheep() {
    final d = _c(0x2b3440), w = _c(0xf3f2ea);
    box(d, -3.6, -3, 1.4, 4);
    box(d, 2, -3, 1.4, 4);
    for (final (x, y, r) in const [(-3.0, -5.0, 3.3), (0.0, -6.3, 3.6), (3.0, -5.0, 3.3), (0.0, -4.0, 3.4)]) {
      dot(w, x, y, r);
    }
    dot(d, 6, -6, 2.1);
  }

  void bowl() {
    steam(0, -15);
    poly(_c(0xf4efe4), [-9.5, -11, 9.5, -11, 5.5, -1, -5.5, -1]);
    box(_c(0x2f6f7d), -10.5, -12.5, 21, 2.6, 1.3);
    box(_c(0xd9d0bd), -5, -1.5, 10, 2.5, 1);
  }

  void cup() {
    steam(-1, -14);
    box(_c(0xf4efe4), -7, -12, 12, 12.5, 2.5);
    c.drawArc(Rect.fromCircle(center: const Offset(5, -7), radius: 3.4), -1.4, 2.8, false, line(_c(0xf4efe4), 2));
    box(_c(0x7a4a2c), -5.5, -12, 9, 1.8, .9);
  }

  void cake() {
    box(_c(0xe9b7a4), -7, -9, 14, 9.5, 1.5);
    box(_c(0xfff4e6), -7.6, -11, 15.2, 4, 2);
    dot(_c(0xc33d3d), 0, -12.6, 2);
  }

  void tent(int v, int d) {
    poly(_c(v), const [-13, 1, 0, -17, 13, 1]);
    poly(_c(d), const [-4.5, 1, 0, -17, 4.5, 1]);
    poly(_c(night ? 0x5e2f22 : 0x6b4a33), const [-3, 1, 0, -10, 3, 1]);
  }

  void fire() {
    lines(_c(0x5b3a28), 2.2, const [-5, 1, 5, -2, 5, 1, -5, -2]);
    glow(0, -5, night ? 26 : 12, _c(0xffaa46), night ? .6 : .3);
    poly(_c(0xff9b3d), const [-4.4, -2, -1.5, -9, 0, -7, 1.5, -13, 4.4, -2]);
    poly(_c(0xffe08a), const [-2, -2, 0, -7.5, 2, -2]);
  }

  void peak(double h, int l, int d, [bool flag = false]) {
    final w = h * .72;
    poly(_c(l), [-w, 3, 0, -h, w, 3]);
    poly(_c(d), [0, 3, 0, -h, w, 3]);
    if (h > 17) {
      final y = -h * .68, x = w * .32;
      poly(_white, [-x, y, 0, -h, x, y, x * .35, y + 3, 0, y, -x * .4, y + 3.4]);
    }
    if (flag) {
      lines(_c(0x33424d), 1.2, [0, -h, 0, -h - 9]);
      poly(_c(0xe2523c), [0, -h - 9, 8, -h - 6.5, 0, -h - 4]);
    }
  }

  void hut() {
    final lit = _c(night ? 0xffd98a : 0x5d7487);
    box(_c(0xdfe5ea), -9, -12, 18, 13);
    poly(_c(0xa24d3c), const [-12, -11, 0, -22, 12, -11]);
    box(_c(0x8a4032), 4, -21, 3.4, 7);
    box(lit, -5.5, -8.5, 5, 5, .6);
    box(lit, 2, -8.5, 4, 9.5, .6);
    if (night) glow(-3, -6, 17, _c(0xffd98a), .4);
  }

  void house(int k, double h) {
    final w = 7.4 + _rnd(k) * 1.8;
    box(_c(const [0x8a97a1, 0xa3917d, 0x74858f, 0xb9a88c][k % 4]), -w / 2, -h, w, h + 3, 1);
    if (_rnd(k + 4) > .72 && h > 22) lines(_c(0x5b6871), 1.2, [0, -h, 0, -h - 6]);
    for (var y = -h + 4; y < -3; y += 5) {
      for (final x in [-w / 2 + 1.6, w / 2 - 3.6]) {
        box(_c(night ? (_rnd(y * 9.1 + k * x) > .35 ? 0xffd98a : 0x4a545c) : 0xe4eff4), x, y, 2, 2.6);
      }
    }
  }

  void lighthouse() {
    poly(_c(0xf1ece1), const [-5, 1, -3.4, -25, 3.4, -25, 5, 1]);
    poly(_c(0xb8484f), const [-4.4, -8, -3.9, -15, 3.9, -15, 4.4, -8]);
    box(_c(0x33424d), -4.6, -27, 9.2, 2.4, 1);
    box(_c(0xffe08a), -2.6, -32, 5.2, 5);
    poly(_c(0xb8484f), const [-4, -32, 0, -37, 4, -32]);
    if (night) glow(0, -29, 34, _c(0xffdc82), .55);
  }

  void pond() {
    c.drawOval(Rect.fromCenter(center: const Offset(0, 1.5), width: 38, height: 7.2), fill(_c(night ? 0x3f7c93 : 0x8fd0e0)));
    c.drawOval(Rect.fromCenter(center: const Offset(4, -2), width: 8.8, height: 4.8), fill(_white));
    dot(_white, 8, -5.6, 1.9);
    poly(_c(0xe6953a), const [9.6, -6, 12.4, -5.2, 9.6, -4.6]);
  }

  void stall() {
    box(_c(0xb98a5a), -10, -7, 20, 7.5, 1);
    lines(_c(0x6b4a33), 1.6, const [-9, 0, -9, -17, 9, 0, 9, -17]);
    for (var i = 0; i < 5; i++) {
      box(_c(i.isEven ? 0xd0493f : 0xfff4e6), -11 + i * 4.4, -19, 4.4, 6, 1.5);
    }
    for (final (x, v) in const [(-6.0, 0xe0a93f), (-1.0, 0xcf5f47), (4.0, 0x57a377)]) {
      dot(_c(v), x + 1, -8.5, 2.2);
    }
  }

  void car(int v) {
    box(_c(v), -9, -8, 18, 6.5, 2);
    box(_c(v), -5, -12.5, 10.5, 6, 2.4);
    box(_c(night ? 0xffd98a : 0xe4f2f6), -3.6, -11.2, 3.4, 3.4, .8);
    box(_c(night ? 0xffd98a : 0xe4f2f6), .8, -11.2, 3.4, 3.4, .8);
    dot(_c(0x2b3440), -5, -1.4, 2.3);
    dot(_c(0x2b3440), 5, -1.4, 2.3);
    if (night) glow(11, -5, 13, _c(0xffe3a0), .6);
  }

  void balloon(Color v) {
    lines(_c(0x6b5a4a), .9, const [-3, -9, -2, -5, 3, -9, 2, -5]);
    c.drawOval(Rect.fromCenter(center: const Offset(0, -20), width: 19, height: 22), fill(v));
    c.drawOval(Rect.fromCenter(center: const Offset(0, -20), width: 7, height: 22), fill(_mix(v, _white, .45)));
    box(_c(0x8a5f3c), -2.6, -5, 5.2, 4, 1);
  }

  void props(Task t, void Function(double m, double z, VoidCallback f) put) {
    final d = t.dur.toDouble(), mid = t.start + d / 2, n = night;
    switch (worldOf(t)) {
      case World.sleep:
        each(t, 31, 12, 26, (k, m, z) => put(m, z, _rnd(k * 3 + 1) > .76 ? sheep : () => fir(_c(n ? 0x25505c : 0x33737a), 13 + _rnd(k) * 10)));
        put(mid, .62 + .6 * _unit(d / 240), hut);
      case World.meal:
        if (d < 80) {
          put(mid, .72 + .33 * _unit((d - 15) / 45), d < 40 ? cup : bowl);
        } else {
          final q = _unit((d - 75) / 20);
          put(mid, 1.08, bowl);
          put(mid - 34, q, cup);
          put(mid + 34, q, cake);
          each(t, 38, 14, 58, (k, m, z) => put(m, z, () => tree(_c(n ? 0x5b7a3f : 0x93ad55), 19)));
        }
      case World.walk:
        final w = _unit((d - 130) / 30);
        w > 0 ? put(mid, w, pond) : put(mid, _unit((d - 40) / 20) * .95, () => lines(_c(0x6b4a33), 1.8, const [-7, -4, 7, -4, -7, -8, 7, -8, -5, 0, -5, -8, 5, 0, 5, -8]));
        each(t, 15.5, 7, w > 0 ? 38 * w : (d > 45 ? 14 : 0), (k, m, z) => put(m, z, () => _rnd(k * 7) > .48
            ? tree(_c(n ? 0x2f7058 : const [0x63b27f, 0x7fbd6c, 0x4f9f78][k % 3]), 14 + _rnd(k) * 12)
            : fir(_c(n ? 0x1f5446 : 0x2c7657), 17 + _rnd(k) * 13)));
      case World.rest:
        each(t, 43, 12, d < 70 ? 20 : 46, (k, m, z) => put(m, z, () => fir(_c(n ? 0x2b4c46 : 0x4d7f5c), 14 + _rnd(k) * 10)));
        put(mid - 54, _unit((d - 170) / 30) * .85, () => tent(0xcfe0d6, 0x86a79b));
        put(mid - (d < 70 ? 0 : 15), .7 + .42 * _unit(d / 120), () => tent(0xf3dcae, 0xcf9a5b));
        put(mid + 22, _unit((d - 60) / 20), fire);
      case World.work:
        each(t, 17.5, 7, 0, (k, m, z) => put(m, 1, () => house(k, (9 + _rnd(k * 5) * 10 + math.min<double>(19.0, d / 13) * math.sin((m - t.start) / d * math.pi)) * z)));
      case World.sport:
        final h = 13.0 + math.min<double>(23.0, d / 6);
        each(t, 36, 12, h * .84, (k, m, z) => put(m, z, () => peak(h * (.45 + _rnd(k) * .25), 0x8896a0, 0x74838d)));
        put(mid, 1, () => peak(h, 0xa3b0b9, 0x7d8c97, true));
      case World.study:
        each(t, 27, 11, 17, (k, m, z) => put(m, z, () {
              for (var i = 0; i < 2 + (_rnd(k) * 3).floor(); i++) {
                final w = 10 + _rnd(k * 3 + i) * 4;
                box(_c(const [0xc9705f, 0xe0b45a, 0x5f8f9c, 0x8a6b9a][(k + i) % 4]), -w / 2 + (_rnd(k + i * 9) - .5) * 2, -3.4 * (i + 1), w, 3, .8);
              }
            }));
        put(mid, .62 + .46 * _unit(d / 120), lighthouse);
      case World.shop:
        each(t, 40, 14, 24, (k, m, z) => put(m, z * .85, k.isEven ? stall : () => tree(_c(n ? 0x2f7058 : 0x6aae7d), 18)));
        put(mid, .75 + .35 * _unit(d / 90), stall);
      case World.road:
        each(t, 33, 10, 20, (k, m, z) => put(m, z, () => _rnd(k) > .6 ? car(0x5f8f9c) : fir(_c(n ? 0x1f5446 : 0x3b7d5e), 14 + _rnd(k + 2) * 9)));
        put(mid, .8 + .3 * _unit(d / 90), () => car(0xe2583e));
      case World.love:
        each(t, 19, 8, 0, (k, m, z) => put(m, z, () => tree(_c(n ? const [0xa85c74, 0x8f4f6e][k % 2] : const [0xf2a3b3, 0xe87f97][k % 2]), 14 + _rnd(k) * 13)));
      case World.other:
        each(t, 34, 11, 24, (k, m, z) => put(m, z, () => tree(_mix(t.color, _c(n ? 0x14303f : 0x2c7657), .35), 13 + _rnd(k) * 9)));
        put(mid, .7 + .35 * _unit(d / 90), () => balloon(t.color));
    }
  }

  void soil(Task t, double from, double to) {
    final base = (t.start + t.shift).toDouble();
    int first(double step) => ((from - base) / step).floor();
    switch (worldOf(t)) {
      case World.sleep:
        ring(from, to, (_) => -kSoil, 20, _c(0x33527f));
        for (var k = first(9); base + k * 9 < to; k++) {
          final p = at(base + k * 9 + _rnd(k + 300) * 8, -kSoil + 3 + _rnd(k + 90) * (kSoil + 3));
          dot(_c(0xfff6d6).withValues(alpha: .45 + _rnd(k + 7) * .5), p.dx, p.dy, .6 + _rnd(k + 31) * .9);
        }
        for (var m = base + 60 - 1520; m < to; m += 190) {
          if (m < from) continue;
          final p = at(m, -9);
          dot(_c(0xffe9ad), p.dx, p.dy, 4.6);
          dot(_c(0x3d5f91), p.dx + 2.4, p.dy - 1.6, 4);
        }
      case World.work:
        ring(from, to, (_) => -20, 13, _c(0x6e5f4c));
        ring(from, to, (_) => -1, 9, _c(0x46525c));
        for (var k = first(14); base + k * 14 < to; k++) {
          ring(base + k * 14 + 3, base + k * 14 + 9, (_) => -1, 1.3, _c(0xf3e3b0));
        }
        ring(from, to, (_) => -14, 8, _c(0x2f3a42));
        if (t.dur < 40) return;
        final n = math.max(1, (t.dur - 22) ~/ 20);
        final s = (from + to) / 2 - n * 10;
        for (var i = 0; i < n; i++) {
          ring(s + i * 20 + 4, s + i * 20 + 16, (_) => -14, 5.4, _c(0xe2583e), StrokeCap.round);
          ring(s + i * 20 + 5, s + i * 20 + 15, (_) => -13.6, 1.8, _c(0xfff1cf), StrokeCap.round);
        }
      case World.walk || World.love || World.road:
        final road = worldOf(t) == World.road;
        for (var k = first(6); base + k * 6 < to; k++) {
          final p = at(base + k * 6, -kSoil + 2 + _rnd(k + 60) * (kSoil + 2));
          dot(_c(const [0xf4d35e, 0xf7f3e8, 0xe98aa0, 0x3f8461, 0x3f8461][(_rnd(k + 11) * 5).floor()]), p.dx, p.dy, 1.25);
        }
        if (road) {
          ring(from, to, (_) => -10, 11, _c(0x46525c));
          for (var k = first(16); base + k * 16 < to; k++) {
            ring(base + k * 16 + 4, base + k * 16 + 11, (_) => -10, 1.5, _c(0xf3e3b0));
          }
        } else {
          ring(from, to, (m) => -11 + 4.5 * math.sin((m - base) / 11), 4.6, _c(0xe9d9ae));
        }
      case World.rest:
        for (final (i, v) in const [0xe08a5b, 0xc55f43, 0xe6a56b, 0xa94f3b].indexed) {
          ring(from, to, (m) => -2 - i * 7 + 1.7 * math.sin((m - base) / (17 + i * 4) + i * 2), 6.2, _c(v));
        }
      case World.meal || World.shop:
        final red = _c(worldOf(t) == World.meal ? 0xd0493f : 0x5f9c8a);
        for (var k = first(9.6) - 1; base + k * 9.6 < to; k++) {
          for (var j = -3; j < 3; j++) {
            if ((k + j).isOdd) cell(base + k * 9.6, base + k * 9.6 + 9.8, j * 6.0 - 6, j * 6.0, red);
          }
        }
      case World.sport:
        for (var i = 0; i < 4; i++) {
          ring(from, to, (_) => -2 - i * 6.2, 1.2, _c(0xffeee2));
          for (var m = base + 20 - 1440; m < to; m += 60) {
            if (m > from) cell(m, m + 4, -2 - i * 6.2, -5.1 - i * 6.2, _c(0xffeee2));
          }
        }
      case World.study:
        for (var k = first(11) - 1; base + k * 11 < to; k++) {
          final m = base + k * 11 + _rnd(k + 50) * 3, e = base + (k + 1) * 11 + _rnd(k + 51) * 3;
          cell(m, e + .2, -kSoil - 2, 20, _c(const [0xc9705f, 0xe0b45a, 0x4f8794, 0x8a6b9a, 0xe8dcc2, 0x577a63][(k + 600) % 6]));
          cell(m + 1.6, e - 1.6, -5, -7, _white.withValues(alpha: .6));
          cell(m + 1.6, e - 1.6, -15, -16.6, _white.withValues(alpha: .45));
        }
      case World.other:
        for (var i = 0; i < 3; i++) {
          ring(from, to, (m) => -3 - i * 9 + 1.5 * math.sin((m - base) / 15 + i), 4, _mix(t.color, i.isEven ? _white : _c(0x12293a), .22));
        }
    }
  }

  void land(Task t) {
    final from = t.start + 1.6, to = t.start + t.dur - 1.6, n = math.max(10, ((to - from) / 4).ceil());
    final own = worldOf(t) == World.other;
    final (v, l, _, _) = kLands[worldOf(t)]!;
    final base = own ? t.color : _c(v), edge = own ? _mix(t.color, _white, .55) : _c(l);
    final top = [for (var i = 0; i <= n; i++) at(from + (to - from) * i / n, height(t, from + (to - from) * i / n))];
    c.save();
    c.clipPath(Path()..addPolygon([...top, for (var i = n; i >= 0; i--) at(from + (to - from) * i / n, -kSoil)], true));
    final all = Rect.fromCircle(center: Offset.zero, radius: 200);
    c.drawRect(all, fill(base));
    soil(t, from, to);
    if (night) c.drawRect(all, fill(_c(0x0c263a).withValues(alpha: .36)));
    c.restore();
    c.drawPath(Path()..addPolygon(top, false), line(night ? _mix(edge, _c(0x14303f), .35) : edge, 2.6));
    props(t, (m, z, f) {
      final x = m.clamp(from + 3, math.max(from + 3, to - 3)).toDouble();
      if (z * grow < .03 || t.dur > 40 && (x - m).abs() > 8) return;
      stand(x, height(t, x) - 1, z * grow, f);
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    c = canvas;
    c.save();
    c.translate(g.center.dx, g.center.dy);
    c.scale(g.k);
    final ink = heaven.inkTop, day = heaven.day;
    // орбіта: шлях сонця суцільний, шлях місяця крапками
    final arc = Rect.fromCircle(center: Offset.zero, radius: kOrbit);
    c.drawArc(arc, a(heaven.dawn), a(heaven.dusk) - a(heaven.dawn), false, line(day ? _c(0xfff6dc).withValues(alpha: .85) : _c(0xffcf87).withValues(alpha: .45), 2));
    for (var m = heaven.dusk + 9; m < heaven.dawn + kDay - 4; m += 10) {
      final p = Offset.fromDirection(a(m), kOrbit);
      dot(ink.withValues(alpha: .36), p.dx, p.dy, .8);
    }
    c.drawCircle(Offset.zero, kR + 62, Paint()..shader = RadialGradient(colors: [
      _mix(heaven.bottom, _white, day ? .5 : .12).withValues(alpha: .52), heaven.bottom.withValues(alpha: 0),
    ], stops: const [(kR - 6) / (kR + 62), 1]).createShader(Rect.fromCircle(center: Offset.zero, radius: kR + 62)));
    // сонце або місяць
    if (now != null) {
      final p = Offset.fromDirection(a(now!), kOrbit);
      if (heaven.day) {
        final v = _mix(_c(0xff8a4c), _c(0xffd35a), _unit(math.min(now! - heaven.dawn, heaven.dusk - now!) / 110));
        glow(p.dx, p.dy, 60, v, .6);
        dot(v, p.dx, p.dy, 13);
      } else {
        glow(p.dx, p.dy, 42, _c(0xdce8f0), .4);
        dot(_c(0xeef1ea), p.dx, p.dy, 12);
        for (final (x, y, r) in const [(-3.5, -3.0, 3.0), (4.0, 3.0, 2.2), (-2.0, 5.5, 1.5)]) {
          dot(_c(0xb4c0c6), p.dx + x, p.dy + y, r);
        }
      }
    }
    // вільний час: галявина
    final grass = _c(day ? 0x8fae93 : 0x28464f);
    c.drawPath(Path()..addPolygon([for (var i = 0; i < 360; i++) at(i * 4, 5 + 4 * math.sin(i / 20 * math.pi) + 3 * math.sin(i / 360 * 28 * math.pi + 2))], true), fill(_mix(grass, heaven.bottom, .45)));
    dot(grass, 0, 0, kR + 2);
    for (var i = 0; i < 64; i++) {
      final m = i * 22.5 + _rnd(i) * 14;
      if (tasks.any((t) => t.covers(m.round()))) continue;
      stand(m, 1.5, grow, () => lines(_mix(grass, _c(day ? 0x3c6e50 : 0x78a096), .55), 1.2, const [-1, 1, -2.4, -3.5, 0, 1, 0, -3.5, 1, 1, 2.4, -3.5]));
    }
    final order = [...tasks]..sort((x, y) => y.dur != x.dur ? y.dur.compareTo(x.dur) : tasks.indexOf(x).compareTo(tasks.indexOf(y)));
    order.forEach(land);
    // серце планети з годинами
    dot(_c(day ? 0xf3f1e4 : 0x0c2230), 0, 0, kR - kSoil);
    final core = _c(day ? 0x12293a : 0xeef3ee);
    final hours = thin.isEmpty ? kR - kSoil - 10 : kR - kSoil - 16;
    for (final t in thin) {
      c.drawArc(Rect.fromCircle(center: Offset.zero, radius: kR - kSoil - 4), a(t.start) + .012, t.dur / kDay * 2 * math.pi - .024, false, line(t.color, 4, StrokeCap.butt));
    }
    for (var h = 0; h < 24; h++) {
      final p = Offset.fromDirection(a(h * 60), hours);
      if (h % 6 != 0) {
        dot(core.withValues(alpha: h % 3 == 0 ? .5 : .28), p.dx, p.dy, h % 3 == 0 ? 1.5 : .9);
      } else {
        paintText(c, '$h', p, ts(11.5, FontWeight.w600, core.withValues(alpha: .72)));
      }
    }
    final s = selected;
    if (s != null) {
      for (final m in [s.start, s.start + s.dur]) {
        final p = at(m, -6);
        c.drawLine(at(m, -kSoil + 1), at(m, 13), line(_white, 2.4));
        glow(p.dx, p.dy, 19, _c(0x00141e), .4);
        dot(_white, p.dx, p.dy, 9);
        dot(_c(0x12293a), p.dx, p.dy, 3);
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(PlanetPainter oldDelegate) => true;
}

void paintText(Canvas c, String s, Offset at, TextStyle style) {
  final p = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();
  p.paint(c, at - Offset(p.width / 2, p.height / 2));
  p.dispose();
}

/// Власні іконки: меню, плюс, порівняння, кільця, планета.
class Glyph extends CustomPainter {
  Glyph(this.name, this.color);
  final String name;
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    c.translate(s.width / 2, s.height / 2);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    void l(double x, double y, double u, double v) => c.drawLine(Offset(x, y), Offset(u, v), p);
    switch (name) {
      case 'menu':
        l(-9, -3.5, 9, -3.5);
        l(-9, 3.5, 3, 3.5);
      case 'plus':
        l(-8, 0, 8, 0);
        l(0, -8, 0, 8);
      case 'compare':
        c.drawCircle(const Offset(-3.6, 0), 6.6, p);
        c.drawCircle(const Offset(3.6, 0), 6.6, p);
      case 'rings':
        for (final r in const [3.0, 6.6, 10.2]) {
          c.drawCircle(Offset.zero, r, p..strokeWidth = 1.7);
        }
      case 'planet':
        c.drawCircle(const Offset(-1, 2), 6.4, p);
        c.drawCircle(const Offset(8.5, -7), 2.4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(Glyph o) => o.color != color || o.name != name;
}

Widget glyphButton(String label, String glyph, Color color, VoidCallback onTap, {Color? back}) => IconButton(
    tooltip: label,
    onPressed: onTap,
    style: IconButton.styleFrom(fixedSize: const Size(48, 48), backgroundColor: back),
    icon: CustomPaint(size: const Size.square(24), painter: Glyph(glyph, color)));

/// Вигляд головного екрана.
extension HomeLook on _HomePageState {
  Heaven get heaven => Heaven.of(now);

  Task? _hit(Offset pos, DialGeometry g) {
    final found = cur.at(g.minuteAt(pos).floor() % kDay)..sort((a, b) => a.dur.compareTo(b.dur));
    return (pos - g.center).distance / g.k > kR + 12 ? found.lastOrNull : found.firstOrNull;
  }

  Widget _portrait(BoxConstraints area, Sky sky) {
    const nav = 64.0, info = 92.0;
    final h = area.maxHeight, w = area.maxWidth;
    final big = math.min(w, h - nav - info).clamp(180.0, 480.0).toDouble();
    final small = math.min(w, h * .46).clamp(180.0, big).toDouble();
    return TweenAnimationBuilder<double>(
        tween: Tween(end: listOpen ? 1.0 : 0.0),
        duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 380),
        curve: Curves.easeInOutCubic,
        builder: (context, t, _) {
          final size = big + (small - big) * t;
          final top = (h - nav - info) * (1 - t) + size * t;
          return Column(children: [
            SizedBox(height: top, child: Center(child: _face(size, sky))),
            SizedBox(height: info * (1 - t), child: t > .5 ? null : Opacity(opacity: 1 - 2 * t, child: OverflowBox(maxHeight: info, minHeight: info, alignment: Alignment.topCenter, child: _info()))),
            SizedBox(height: nav, child: _bar(sky)),
            Expanded(child: t == 0 ? const SizedBox() : Opacity(opacity: t, child: _list(sky))),
          ]);
        });
  }

  Widget _list(Sky sky) => Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(color: sky.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
      clipBehavior: Clip.antiAlias,
      child: Material(type: MaterialType.transparency, child: _rows(sky)));

  Widget _info() {
    final ink = heaven.inkBottom;
    final soft = ts(14.5, FontWeight.w500, ink.withValues(alpha: .86));
    final next = isToday ? cur.next(now) : null;
    if (showFact && fact.tasks.isEmpty && plan.tasks.isNotEmpty) return Center(child: _pill('Заповнити з плану', _fillFact));
    if (!showFact && plan.tasks.isEmpty) return Center(child: _pill('Вибрати шаблон', _templates));
    return Column(children: [
      if (selected != null) ...[
        const SizedBox(height: 14),
        Text('Тягни за краї, щоб змінити тривалість,', style: soft),
        Text('за середину, щоб пересунути', style: soft),
      ] else if (showFact) ...[
        const SizedBox(height: 14),
        Text('Тонке кільце всередині показує план', style: soft),
      ] else if (next != null) ...[
        Text('Далі', style: soft),
        Text('${next.title} о ${clock(next.start)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(18, FontWeight.w600, ink)),
        const SizedBox(height: 3),
        Text('Вільно за добу ${span(cur.free)}', style: soft),
      ],
    ]);
  }

  Widget _pill(String label, VoidCallback onTap) {
    final ink = heaven.inkBottom;
    return FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: heaven.bottom, minimumSize: const Size(0, 46), textStyle: ts(15, FontWeight.w600, ink)),
        child: Text(label));
  }

  Widget _face(double size, Sky sky) => SizedBox(
      width: size,
      height: size,
      child: Stack(children: [
        _dial(size, sky),
        Positioned(
            top: 0,
            right: 12 * size / 390,
            child: Semantics(
                selected: showFact,
                child: glyphButton(showFact ? 'Повернутися до плану' : 'Порівняти з реальним днем', 'compare', showFact ? heaven.top : heaven.inkTop,
                    isFuture ? () => _say('Цей день ще попереду') : () => _do(() {
                          showFact = !showFact;
                          selected = null;
                        }),
                    back: showFact ? heaven.inkTop : null))),
      ]));

  Widget _bar(Sky sky) {
    final ink = heaven.inkBottom;
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          glyphButton('Меню', 'menu', ink, () => shell.currentState?.openDrawer()),
          TextButton.icon(
              onPressed: () => _do(() => listOpen = !listOpen),
              iconAlignment: IconAlignment.end,
              style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 48), textStyle: ts(15.5, FontWeight.w600, ink)),
              icon: Icon(listOpen ? Icons.expand_more_rounded : Icons.expand_less_rounded, size: 22, color: ink),
              label: Text(showFact ? 'Порівняння' : 'Розклад')),
          glyphButton('Річні кільця', 'rings', ink, _rings),
        ]));
  }

  Future<void> _rings() async {
    final d = await Navigator.of(context).push(MaterialPageRoute<DateTime>(builder: (_) => RingsPage(days: ringDays(store), now: now)));
    if (d != null && mounted) _do(() => _open(d));
  }

  Widget _header(Sky sky) {
    final ink = heaven.inkTop;
    const months = ['січня', 'лютого', 'березня', 'квітня', 'травня', 'червня', 'липня', 'серпня', 'вересня', 'жовтня', 'листопада', 'грудня'];
    final near = {_HomePageState._date(0): 'Сьогодні, ', _HomePageState._date(-1): 'Учора, ', _HomePageState._date(1): 'Завтра, '}[day] ?? '';
    return Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 14, 0),
        child: Row(children: [
          Expanded(
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v.abs() > 150) _go(v > 0 ? -1 : 1);
                  },
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(fit: BoxFit.scaleDown, child: Text(kWeekdays[day.weekday - 1], style: disp(26, ink))),
                    Text('$near${day.day} ${months[day.month - 1]}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, FontWeight.w500, ink.withValues(alpha: .86))),
                  ]))),
          if (!isToday) glyphButton('Повернутися до сьогодні', 'planet', ink, () => _do(() => _open(_HomePageState._date(0)))),
          glyphButton('Додати справу', 'plus', ink, _addNext),
        ]));
  }

  Widget _dial(double size, Sky sky) {
    final g = DialGeometry(size);
    return SizedBox.square(
        dimension: size,
        child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTapUp: (d) => _tap(d.localPosition, g),
            onPanStart: (d) => _panStart(d.localPosition, g),
            onPanUpdate: (d) => _panUpdate(d.localPosition, g),
            onPanEnd: (_) => _panEnd(),
            onPanCancel: _panEnd,
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(
                  child: AnimatedBuilder(
                      animation: intro,
                      builder: (context, _) => CustomPaint(
                          painter: PlanetPainter(
                              g: g, tasks: cur.tasks, thin: showFact ? plan.tasks : fact.tasks, selected: selected, now: isToday ? now : null, heaven: heaven,
                              grow: MediaQuery.of(context).disableAnimations ? 1 : Curves.easeOutBack.transform(intro.value))))),
              SizedBox(width: g.inner * 1.5, height: g.inner * 1.05, child: FittedBox(fit: BoxFit.scaleDown, child: _center(sky))),
            ])));
  }

  Widget _center(Sky sky) {
    final t = selected;
    final running = isToday ? cur.at(now) : <Task>[];
    final next = isToday ? cur.next(now) : null;
    String top, bottom, big;
    if (t != null) {
      (top, big) = (t.title.isEmpty ? 'Нова справа' : t.title, _big(t.dur));
      bottom = '${clock(t.start)} – ${clock(t.end)}';
    } else if (showFact) {
      final match = _match();
      (top, big) = ('Насправді', _big(kDay - cur.free));
      bottom = match == null || fact.tasks.isEmpty ? 'Ще порожньо' : 'Збіг із планом $match%';
    } else if (isToday) {
      big = clock(now);
      top = running.isEmpty ? 'Вільний час' : running.length > 1 ? '${running.first.title} і ще ${running.length - 1}' : running.first.title;
      bottom = running.isNotEmpty ? 'ще ${span(wrap(running.first.end - now))}' : next == null ? 'Справ немає' : 'ще ${span(wrap(next.start - now))}';
    } else {
      (top, big) = ('Вільно за добу', _big(cur.free));
      bottom = cur.tasks.isEmpty ? 'Справ немає' : TemplateSheet._count(cur.tasks.length);
    }
    final small = ts(14.5, FontWeight.w600, sky.ink.withValues(alpha: .86));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: Text(top, maxLines: 1, overflow: TextOverflow.ellipsis, style: small)),
      Text(big, style: disp(big.contains('хв') ? 28 : 34, sky.ink)),
      const SizedBox(height: 2),
      Text(bottom, style: small),
    ]);
  }

  String _big(int m) => m < 60 ? '$m хв' : '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
}

const List<String> kWeekdays = ['Понеділок', 'Вівторок', 'Середа', 'Четвер', 'Пʼятниця', 'Субота', 'Неділя'];

/// Прожиті дні для річних кілець: насправді, а якщо не відмічено, то план.
List<(DateTime, List<Task>)> ringDays(Store store) {
  final today = Store.keyOf(DateTime.now());
  final keys = store.days.keys.where((k) => k.compareTo(today) <= 0).toList()..sort();
  return [
    for (final k in keys)
      if (store.days[k]! case [final plan, final fact] when plan.isNotEmpty || fact.isNotEmpty) (DateTime.parse(k), fact.isNotEmpty ? fact : plan),
  ];
}

class RingsPage extends StatefulWidget {
  const RingsPage({super.key, required this.days, required this.now});
  final List<(DateTime, List<Task>)> days;
  final int now;
  @override
  State<RingsPage> createState() => _RingsPageState();
}

class _RingsPageState extends State<RingsPage> {
  late int pick = widget.days.length - 1;
  void _choose(Offset p, double size) {
    final n = widget.days.length;
    if (n == 0) return;
    final r = (p - Offset(size / 2, size / 2)).distance / (size / 390);
    setState(() => pick = ((r - RingsPainter.core) / RingsPainter.step(n)).floor().clamp(0, n - 1));
  }

  String _date(DateTime d) => '${d.day}.${d.month.toString().padLeft(2, '0')}';
  static String count(int n) => '$n ${n % 10 == 1 && n % 100 != 11 ? 'день' : n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14) ? 'дні' : 'днів'}';

  @override
  Widget build(BuildContext context) {
    final heaven = Heaven.of(widget.now), top = heaven.inkTop, ink = heaven.inkBottom;
    final days = widget.days, n = days.length;
    final from = math.max(0, math.min(n - 7, pick - 3));
    return Theme(
        data: themeFor(Sky.of(widget.now)),
        child: Scaffold(
            backgroundColor: heaven.top,
            body: Stack(children: [
              HeavenView(heaven),
              SafeArea(
                  child: Column(children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 14, 0),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Твої кільця', style: disp(26, top)),
                        Text(n == 0 ? 'Кожен день додає одне кільце' : '${count(n)}, від ${_date(days.first.$1)}', style: ts(15, FontWeight.w500, top.withValues(alpha: .86))),
                      ])),
                      glyphButton('Повернутися до дня', 'planet', top, () => Navigator.of(context).pop()),
                    ])),
                Expanded(
                    child: LayoutBuilder(builder: (context, box) {
                  final size = math.min(box.maxWidth, box.maxHeight).clamp(120.0, 480.0).toDouble();
                  return Center(
                      child: GestureDetector(
                          onTapDown: (d) => _choose(d.localPosition, size),
                          onPanUpdate: (d) => _choose(d.localPosition, size),
                          child: CustomPaint(size: Size.square(size), painter: RingsPainter(days, pick, heaven))));
                })),
                if (n > 0) ...[
                  Text('${kWeekdays[days[pick].$1.weekday - 1]}, ${_date(days[pick].$1)}', style: ts(18.5, FontWeight.w600, ink)),
                  const SizedBox(height: 14),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = from; i < math.min(n, from + 7); i++)
                      Semantics(
                          selected: i == pick,
                          child: InkResponse(
                              radius: 26,
                              onTap: () => setState(() => pick = i),
                              child: SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: CustomPaint(
                                      painter: WeekDot(days[i].$2, i == pick ? ink : null, heaven),
                                      child: Center(child: Text('${days[i].$1.day}', style: ts(13, FontWeight.w600, i == pick ? heaven.bottom : ink))))))),
                  ]),
                ],
                Padding(
                    padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                    child: FilledButton(
                        onPressed: () => Navigator.of(context).pop(n == 0 ? null : days[pick].$1),
                        style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: heaven.bottom, minimumSize: const Size(180, 48), textStyle: ts(15.5, FontWeight.w600, ink)),
                        child: Text(n == 0 ? 'До планети' : 'Відкрити цей день'))),
              ])),
            ])));
  }
}

/// Маленьке коло дня у тижні.
class WeekDot extends CustomPainter {
  WeekDot(this.tasks, this.chosen, this.heaven);
  final List<Task> tasks;
  final Color? chosen;
  final Heaven heaven;
  @override
  void paint(Canvas canvas, Size size) {
    final g = DialGeometry(size.width), r = size.width / 2;
    if (chosen != null) canvas.drawCircle(g.center, r - 8, Paint()..color = chosen!);
    if (tasks.isNotEmpty) paintThin(canvas, g, tasks, r - 4, 3.6, _c(heaven.day ? 0xcddccf : 0x28505c), .1);
  }

  @override
  bool shouldRepaint(WeekDot oldDelegate) => true;
}

class RingsPainter extends CustomPainter {
  RingsPainter(this.days, this.pick, this.heaven);
  final List<(DateTime, List<Task>)> days;
  final int pick;
  final Heaven heaven;
  static const double core = 16;
  // Перші кільця широкі, а коли днів багато, вони тоншають, щоб уміститися.
  static double step(int n) => math.min(24.0, (168 - core) / math.max(1, n));

  @override
  void paint(Canvas c, Size size) {
    c.translate(size.width / 2, size.height / 2);
    c.scale(size.width / 390);
    final n = days.length, w = step(n), edge = core + w * n;
    final free = _c(heaven.day ? 0xefe6d0 : 0x1b3a46);
    void arc(double r, double from, double to, double width, Color v) {
      final p = Path(), q = r / 168, k = math.max(4, ((to - from) * 14).ceil());
      for (var i = 0; i <= k; i++) {
        final a = from + (to - from) * i / k;
        final o = Offset.fromDirection(a, r * (1 + q * (.014 * math.sin(a * 3 + .6) + .01 * math.sin(a * 5 + 2.1) + .008 * math.sin(a * 8 + 4))));
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      c.drawPath(p, Paint()..color = v..style = PaintingStyle.stroke..strokeWidth = width);
    }

    double a(num m) => m / kDay * 2 * math.pi - math.pi / 2;
    c.drawCircle(Offset.zero, core, Paint()..color = free);
    for (final (i, d) in days.indexed) {
      final r = core + w * (i + .5);
      arc(r, 0, 2 * math.pi, w + .5, free);
      for (final t in [...d.$2]..sort((x, y) => y.dur.compareTo(x.dur))) {
        arc(r, a(t.start), a(t.start + t.dur), w * .84, heaven.day ? t.color : _mix(t.color, _c(0x14303f), .14));
      }
    }
    if (n > 0) arc(core + w * (pick + .5), 0, 2 * math.pi, w > 5 ? 1.6 : 2, _c(heaven.day ? 0x12293a : 0xffffff));
    for (final h in const [0, 6, 12, 18]) {
      paintText(c, '$h', Offset.fromDirection(a(h * 60), math.min(edge + 16, 186)), ts(12, FontWeight.w600, heaven.inkTop.withValues(alpha: .75)));
    }
  }

  @override
  bool shouldRepaint(RingsPainter o) => o.pick != pick || o.heaven.top != heaven.top;
}
