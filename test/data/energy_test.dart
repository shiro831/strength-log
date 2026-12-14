import 'package:flutter_app/data/energy.dart';
import 'package:flutter_app/data/models/app_settings.dart';
import 'package:flutter_app/data/models/body_weight_entry.dart';
import 'package:flutter_app/data/models/energy_profile.dart';
import 'package:flutter_app/data/models/meal.dart';
import 'package:flutter_app/data/models/workout_session.dart';
import 'package:flutter_test/flutter_test.dart';

const male = EnergyProfile(sex: Sex.male, age: 30, heightCm: 175);
const female = EnergyProfile(sex: Sex.female, age: 30, heightCm: 160);

BodyWeightEntry bw(String id, DateTime d, double kg) =>
    BodyWeightEntry(id: id, date: d, kg: kg);

WorkoutSession ses(DateTime start, int minutes, {bool open = false}) =>
    WorkoutSession(
      id: 's${start.microsecondsSinceEpoch}',
      startedAt: start,
      endedAt: open ? null : start.add(Duration(minutes: minutes)),
    );

void main() {
  test('Mifflin-St Jeor basal rate', () {
    // 10*80 + 6.25*175 - 5*30 + 5 = 1748.75
    expect(basalKcal(male, 80), closeTo(1748.75, 1e-9));
    // 10*55 + 6.25*160 - 150 - 161 = 1239
    expect(basalKcal(female, 55), closeTo(1239, 1e-9));
  });

  test('no estimate without profile or weight', () {
    final day = DateTime(2025, 6, 10);
    expect(
      EnergyEstimator(
        profile: null,
        weights: [bw('a', day, 80)],
        sessions: const [],
      ).on(day),
      isNull,
    );
    expect(
      EnergyEstimator(
        profile: male,
        weights: const [],
        sessions: const [],
      ).on(day),
      isNull,
    );
    final ok = EnergyEstimator(
      profile: male,
      weights: [bw('a', day, 80)],
      sessions: const [],
    );
    expect(ok.ready, isTrue);
  });

  test('daily activity scales basal, training adds MET x kg x hours', () {
    final day = DateTime(2025, 6, 10);
    final e = EnergyEstimator(
      profile: const EnergyProfile(
        sex: Sex.male,
        age: 30,
        heightCm: 175,
        activity: ActivityLevel.light,
      ),
      weights: [bw('a', day, 80)],
      sessions: [ses(DateTime(2025, 6, 10, 18), 60)],
    ).on(day)!;
    expect(e.basal, closeTo(1748.75, 1e-9));
    expect(e.daily, closeTo(1748.75 * 0.375, 1e-9));
    expect(e.training, closeTo(kTrainingNetMet * 80 * 1.0, 1e-9));
    expect(e.total, closeTo(e.basal + e.daily + e.training, 1e-9));

    // another day without training has none
    final rest = EnergyEstimator(
      profile: male,
      weights: [bw('a', day, 80)],
      sessions: [ses(DateTime(2025, 6, 10, 18), 60)],
    ).on(DateTime(2025, 6, 11))!;
    expect(rest.training, 0);
  });

  test('training is capped and unfinished sessions are ignored', () {
    final day = DateTime(2025, 6, 10);
    final capped = EnergyEstimator(
      profile: male,
      weights: [bw('a', day, 80)],
      sessions: [ses(DateTime(2025, 6, 10, 8), 60 * 20)],
    ).on(day)!;
    expect(
      capped.training,
      closeTo(kTrainingNetMet * 80 * kMaxTrainingHours, 1e-9),
    );
    final open = EnergyEstimator(
      profile: male,
      weights: [bw('a', day, 80)],
      sessions: [ses(DateTime(2025, 6, 10, 8), 60, open: true)],
    ).on(day)!;
    expect(open.training, 0);
  });

  test('weight in force on a day: latest on or before, else the earliest', () {
    final e = EnergyEstimator(
      profile: male,
      weights: [
        bw('b', DateTime(2025, 6, 10, 9), 78),
        bw('a', DateTime(2025, 6, 1, 9), 80),
      ],
      sessions: const [],
    );
    expect(e.weightOn(DateTime(2025, 5, 20)), 80); // before the log starts
    expect(e.weightOn(DateTime(2025, 6, 5)), 80);
    expect(e.weightOn(DateTime(2025, 6, 10)), 78); // same day counts
    expect(e.weightOn(DateTime(2025, 6, 20)), 78);
  });

  test('macrosByDay groups meals by calendar day', () {
    Meal m(String id, DateTime d, double p) => Meal(
      id: id,
      date: d,
      slot: MealSlot.lunch,
      name: id,
      protein: p,
      fat: 0,
      carbs: 0,
      note: '',
      ai: false,
    );
    final r = macrosByDay([
      m('a', DateTime(2025, 6, 10, 8), 10),
      m('b', DateTime(2025, 6, 10, 20), 15),
      m('c', DateTime(2025, 6, 11, 8), 7),
    ]);
    expect(r.length, 2);
    expect(r[DateTime(2025, 6, 10)]!.protein, 25);
    expect(r[DateTime(2025, 6, 12)], isNull);
  });

  test('settings: energy profile round trip and old settings load', () {
    expect(const AppSettings().energyProfile, isNull);
    final s = const AppSettings().copyWith(
      sex: 'female',
      age: 28,
      heightCm: 162.5,
      activity: 'active',
    );
    final r = AppSettings.fromJson(s.toJson());
    expect(r.energyProfile!.sex, Sex.female);
    expect(r.energyProfile!.age, 28);
    expect(r.energyProfile!.heightCm, 162.5);
    expect(r.energyProfile!.activity, ActivityLevel.active);
    // settings saved before this feature
    final old = AppSettings.fromJson({'unit': 'kg', 'language': 'ja'});
    expect(old.energyProfile, isNull);
    expect(old.activity, 'desk');
    // partial data is not enough
    expect(
      const AppSettings().copyWith(sex: 'male', age: 30).energyProfile,
      isNull,
    );
  });
}
