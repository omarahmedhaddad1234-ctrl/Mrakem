import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

const lime = Color(0xFFC8FF4D);
const points = {'s': 10, 'm': 25, 'l': 50};
const sizes = {'s': 'صغير', 'm': 'وسط', 'l': 'كبير'};
const cheers = [
  'خلصتها! واحدة نزلت من المراكم 🔥',
  'ده اللي بيفرق يا معلم، كمّل كده 💪',
  'التسويف اتضرب في مقتل 💥',
  'واحدة كمان وتقفل اليوم بضحكة 😎',
];

String key(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime yesterday() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day - 1);
}

void main() => runApp(MaterialApp(
      title: 'مراكم',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: lime, brightness: Brightness.dark),
      ),
      home: const Home(),
    ));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  SharedPreferences? prefs;
  List<Map<String, dynamic>> tasks = [];
  int score = 0, streak = 0, tab = 0, minutes = 25;
  String lastDone = '';
  DateTime day = DateTime.now();
  DateTime? end;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      prefs = p;
      tasks = List<Map<String, dynamic>>.from(jsonDecode(p.getString('tasks') ?? '[]'));
      score = p.getInt('score') ?? 0;
      streak = p.getInt('streak') ?? 0;
      lastDone = p.getString('lastDone') ?? '';
    });
  }

  void save() {
    prefs?.setString('tasks', jsonEncode(tasks));
    prefs?.setInt('score', score);
    prefs?.setInt('streak', streak);
    prefs?.setString('lastDone', lastDone);
  }

  void say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  void toggle(Map<String, dynamic> t) {
    setState(() {
      t['done'] = !t['done'];
      final p = points[t['size']]!;
      if (t['done']) {
        score += p;
        final today = key(DateTime.now());
        if (lastDone != today) {
          streak = lastDone == key(yesterday()) ? streak + 1 : 1;
          lastDone = today;
        }
        say(cheers[Random().nextInt(cheers.length)]);
      } else {
        score = max(0, score - p);
      }
      save();
    });
  }

  Future<void> addTask() async {
    var title = '';
    var size = 'm';
    TimeOfDay? time;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('تاسك جديد'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                autofocus: true,
                decoration: const InputDecoration(labelText: 'اسم التاسك'),
                onChanged: (v) => title = v,
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                for (final s in sizes.keys)
                  ChoiceChip(
                    label: Text('${sizes[s]} +${points[s]}'),
                    selected: size == s,
                    onSelected: (_) => set(() => size = s),
                  ),
              ]),
              TextButton.icon(
                icon: const Icon(Icons.schedule),
                label: Text(time?.format(c) ?? 'الساعة (اختياري)'),
                onPressed: () async {
                  final v = await showTimePicker(context: c, initialTime: TimeOfDay.now());
                  if (v != null) set(() => time = v);
                },
              ),
            ]),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ضيف'))],
        ),
      ),
    );
    if (ok != true || title.trim().isEmpty) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() {
      tasks.add({
        'title': title.trim(),
        'size': size,
        'day': key(day),
        'time': time == null ? '' : '${two(time!.hour)}:${two(time!.minute)}',
        'done': false,
      });
      save();
    });
  }

  void stopFocus() {
    timer?.cancel();
    end = null;
    WakelockPlus.disable();
  }

  void startFocus() {
    WakelockPlus.enable();
    setState(() => end = DateTime.now().add(Duration(minutes: minutes)));
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!DateTime.now().isBefore(end!)) {
        final won = (minutes * 30 / 25).round();
        stopFocus();
        score += won;
        save();
        say('جلسة كاملة! +$won نقطة 🎯');
      }
      setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && end != null) {
      setState(() {
        stopFocus();
        score = max(0, score - 10);
        streak = 0;
        lastDone = '';
        save();
      });
      say('خرجت وقت التركيز: -10 نقط والسلسلة اتصفرت');
    }
  }

  Widget tasksPage() {
    final list = tasks.where((t) => t['day'] == key(day)).toList()
      ..sort((a, b) => (a['time'] == '' ? '99' : a['time'] as String)
          .compareTo(b['time'] == '' ? '99' : b['time'] as String));
    final shown = lastDone == key(DateTime.now()) || lastDone == key(yesterday()) ? streak : 0;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text('$score نقطة  •  سلسلة $shown يوم',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: lime)),
      ),
      OutlinedButton.icon(
        icon: const Icon(Icons.calendar_month),
        label: Text(key(day) == key(DateTime.now()) ? 'النهاردة' : key(day)),
        onPressed: () async {
          final d = await showDatePicker(
              context: context, initialDate: day, firstDate: DateTime(2025), lastDate: DateTime(2035));
          if (d != null) setState(() => day = d);
        },
      ),
      Expanded(
        child: list.isEmpty
            ? const Center(child: Text('لسه مفيش تاسكات 🌱'))
            : ListView(padding: const EdgeInsets.only(bottom: 90), children: [
                for (final t in list)
                  Dismissible(
                    key: ObjectKey(t),
                    background: Container(color: Colors.red),
                    onDismissed: (_) => setState(() {
                      tasks.remove(t);
                      save();
                    }),
                    child: CheckboxListTile(
                      value: t['done'],
                      onChanged: (_) => toggle(t),
                      title: Text(t['title']),
                      subtitle: Text('${sizes[t['size']]} +${points[t['size']]}  ${t['time']}'),
                    ),
                  ),
              ]),
      ),
    ]);
  }

  Widget focusPage() {
    final left = end?.difference(DateTime.now()).inSeconds ?? minutes * 60;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
            style: const TextStyle(fontSize: 72, color: lime)),
        if (end == null)
          Wrap(spacing: 8, children: [
            for (final m in [25, 45, 60])
              ChoiceChip(label: Text('$m دقيقة'), selected: minutes == m, onSelected: (_) => setState(() => minutes = m)),
          ]),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('لو خرجت من التطبيق أو قفلت الشاشة وقت الجلسة هتخسر 10 نقط والسلسلة.',
              textAlign: TextAlign.center),
        ),
        FilledButton(
          onPressed: end == null ? startFocus : () => setState(stopFocus),
          child: Text(end == null ? 'ابدأ الجلسة' : 'إلغاء (من غير نقاط)'),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (prefs == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('مراكم')),
      body: tab == 0 ? tasksPage() : focusPage(),
      floatingActionButton: tab == 0 ? FloatingActionButton(onPressed: addTask, child: const Icon(Icons.add)) : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.checklist), label: 'الجدول'),
          NavigationDestination(icon: Icon(Icons.timer), label: 'تركيز'),
        ],
      ),
    );
  }
}
