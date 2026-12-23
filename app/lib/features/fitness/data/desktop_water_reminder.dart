import 'package:ordo/features/alerts/domain/system_alerts.dart';
import 'package:ordo/features/fitness/data/channel_water_reminder.dart';
import 'package:ordo/features/fitness/domain/water_reminder.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reminds from the app itself, open or next to the clock: whoever holds it
/// calls [tell] every so often, which is when it looks at the time.
final class DesktopWaterReminder implements WaterReminder {
  DesktopWaterReminder(this._alerts, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final SystemAlerts _alerts;
  final DateTime Function() _clock;

  static const _timesKey = 'ordo.water.times';
  static const _lastKey = 'ordo.water.last';

  static const _phrases = [
    'Hora de un vaso de agua',
    'Una pausa y un poco de agua',
    'Tu cuerpo pide agua',
    '¿Un vaso de agua?',
    'Agua ahora, más energía luego',
  ];

  WaterToday? _before;

  @override
  Future<WaterTimes?> times() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = [
      for (final s in prefs.getStringList(_timesKey) ?? const <String>[])
        int.tryParse(s) ?? -1,
    ];
    if (saved case [final from, final to, final every]) {
      final times = WaterTimes(from: from, to: to, every: every);
      if (times.isValid) return times;
    }
    return null;
  }

  @override
  Future<bool> set(WaterTimes times) async {
    // The first one says that it works, which Windows tells no other way.
    if (await this.times() == null) {
      final shown = await _alerts.show((
        title: 'Listo, te recordaré tomar agua',
        body: 'Así te avisará Ordo en esta computadora.',
        movementId: null,
      ));
      if (!shown) return false;
      await _setLast(_clock());
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_timesKey, [
      '${times.from}',
      '${times.to}',
      '${times.every}',
    ]);
    return true;
  }

  @override
  Future<void> turnOff() async =>
      (await SharedPreferences.getInstance()).remove(_timesKey);

  @override
  Future<void> tell(WaterToday? water) async {
    final before = _before;
    _before = water;
    if (water == null) return;
    final now = _clock();
    // Also a glass written down on the phone.
    final had = before?.day == water.day
        ? before!.amount
        : before == null
        // Just opened: when they were drunk is not known.
        ? water.amount
        : 0;
    if (water.amount > had) await _setLast(now);
    final times = await this.times();
    if (times == null) return;
    final prefs = await SharedPreferences.getInstance();
    final next = nextWater(
      times,
      last: DateTime.fromMillisecondsSinceEpoch(prefs.getInt(_lastKey) ?? 0),
      now: now,
      done: water.amount >= water.goal,
    );
    if (next.isAfter(now)) return;
    // First, so that a notice that fails is not tried twice a minute.
    await _setLast(now);
    await _alerts.remindWater(
      title: _phrases[(now.day + now.hour) % _phrases.length],
      body: water.goal > 1
          ? 'Llevas ${water.amount} de ${'${water.goal} ${water.unit}'.trim()} '
                'hoy.'
          : 'Aún no lo marcas hoy.',
      button: waterButton(water),
    );
  }

  Future<void> _setLast(DateTime at) async =>
      (await SharedPreferences.getInstance()).setInt(
        _lastKey,
        at.millisecondsSinceEpoch,
      );

  /// Its button writes it down right away.
  @override
  Future<Map<DateTime, int>> answered() async => const {};
  @override
  Future<void> forget(Map<DateTime, int> taps) async {}
}
