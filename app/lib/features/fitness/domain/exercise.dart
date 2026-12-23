import 'package:ordo/features/fitness/domain/training_plan.dart';

/// What an exercise works, so one can stand in for another.
enum Move { squat, hinge, legs, push, pull, shoulders, core, cardio, mobility }

/// An exercise the app can recommend.
final class Exercise {
  const Exercise(
    this.id,
    this.name,
    this.move,
    this.how, {
    this.places = const {
      TrainingPlace.home,
      TrainingPlace.dumbbells,
      TrainingPlace.gym,
    },
    this.timed = false,
    this.eachSide = false,
    this.hard = false,
    this.impact = false,
  });

  final String id;
  final String name;
  final Move move;

  /// How to do it, in one or two sentences.
  final String how;
  final Set<TrainingPlace> places;

  /// Held for some seconds instead of repeated.
  final bool timed;
  final bool eachSide;

  /// Not for who is starting.
  final bool hard;

  /// Has jumps or runs.
  final bool impact;
}

const Set<TrainingPlace> _weights = {
  TrainingPlace.dumbbells,
  TrainingPlace.gym,
};
const Set<TrainingPlace> _gym = {TrainingPlace.gym};
const Set<TrainingPlace> _dumbbells = {TrainingPlace.dumbbells};
const Set<TrainingPlace> _home = {TrainingPlace.home};
const Set<TrainingPlace> _noGym = {TrainingPlace.home, TrainingPlace.dumbbells};

/// Every exercise, the first of each [Move] being the first recommended.
const List<Exercise> exercises = [
  // Squat
  Exercise(
    'goblet_squat',
    'Sentadilla con mancuerna',
    Move.squat,
    'Sostén la mancuerna contra el pecho y baja como si te sentaras, con la '
        'espalda recta.',
    places: _weights,
  ),
  Exercise(
    'leg_press',
    'Prensa de piernas',
    Move.squat,
    'Baja la plataforma hasta doblar las rodillas a 90° y empuja sin bloquear '
        'las rodillas.',
    places: _gym,
  ),
  Exercise(
    'barbell_squat',
    'Sentadilla con barra',
    Move.squat,
    'Barra sobre la espalda alta, pies al ancho de los hombros. Baja con '
        'control y sube empujando el suelo.',
    places: _gym,
    hard: true,
  ),
  Exercise(
    'chair_squat',
    'Sentadilla a una silla',
    Move.squat,
    'Baja hasta tocar la silla con la cadera y sube sin impulso.',
    places: _noGym,
  ),
  Exercise(
    'squat',
    'Sentadilla',
    Move.squat,
    'Pies al ancho de los hombros. Lleva la cadera atrás y abajo, con los '
        'talones en el suelo.',
    places: _noGym,
  ),
  Exercise(
    'jump_squat',
    'Sentadilla con salto',
    Move.squat,
    'Haz una sentadilla y salta al subir. Cae suave, con las rodillas '
        'dobladas.',
    places: _noGym,
    hard: true,
    impact: true,
  ),
  // Hinge
  Exercise(
    'dumbbell_deadlift',
    'Peso muerto rumano',
    Move.hinge,
    'Con una mancuerna en cada mano, lleva la cadera atrás con la espalda '
        'recta hasta sentir los muslos por detrás.',
    places: _weights,
  ),
  Exercise(
    'leg_curl',
    'Curl de piernas en máquina',
    Move.hinge,
    'Dobla las rodillas llevando el rodillo hacia ti y regresa despacio.',
    places: _gym,
  ),
  Exercise(
    'glute_bridge',
    'Puente de glúteos',
    Move.hinge,
    'Boca arriba con las rodillas dobladas, sube la cadera y aprieta los '
        'glúteos un segundo.',
  ),
  Exercise(
    'good_morning',
    'Buenos días sin peso',
    Move.hinge,
    'De pie, con las manos en la nuca, inclina el tronco desde la cadera con '
        'la espalda recta.',
    places: _noGym,
  ),
  Exercise(
    'single_bridge',
    'Puente a una pierna',
    Move.hinge,
    'Como el puente de glúteos, con una pierna estirada en el aire.',
    places: _noGym,
    eachSide: true,
    hard: true,
  ),
  // One leg at a time
  Exercise(
    'step_up',
    'Subidas a un escalón',
    Move.legs,
    'Sube a un escalón firme empujando con el talón y baja despacio.',
    eachSide: true,
  ),
  Exercise(
    'back_lunge',
    'Zancada hacia atrás',
    Move.legs,
    'Da un paso atrás y baja la rodilla casi hasta el suelo. Regresa '
        'empujando con la pierna de adelante.',
    eachSide: true,
  ),
  Exercise(
    'calf_raise',
    'Elevación de talones',
    Move.legs,
    'De pie, sube los talones lo más que puedas y baja despacio.',
  ),
  Exercise(
    'split_squat',
    'Sentadilla búlgara',
    Move.legs,
    'Con el pie de atrás sobre una silla o banco, baja recto y sube.',
    eachSide: true,
    hard: true,
  ),
  // Push
  Exercise(
    'dumbbell_press',
    'Press de pecho con mancuernas',
    Move.push,
    'Boca arriba, empuja las mancuernas hacia el techo y baja hasta que los '
        'codos queden a la altura del pecho.',
    places: _weights,
  ),
  Exercise(
    'chest_machine',
    'Press de pecho en máquina',
    Move.push,
    'Ajusta el asiento para que las manos queden a la altura del pecho y '
        'empuja sin bloquear los codos.',
    places: _gym,
  ),
  Exercise(
    'bench_press',
    'Press de banca con barra',
    Move.push,
    'Baja la barra al pecho con control y empuja. Pide a alguien que te cuide.',
    places: _gym,
    hard: true,
  ),
  Exercise(
    'wall_pushup',
    'Flexiones en la pared',
    Move.push,
    'Manos en la pared a la altura del pecho. Acércate doblando los codos y '
        'empuja.',
    places: _home,
  ),
  Exercise(
    'knee_pushup',
    'Flexiones con rodillas apoyadas',
    Move.push,
    'Manos bajo los hombros y rodillas en el suelo. Baja el pecho con el '
        'cuerpo recto.',
    places: _noGym,
  ),
  Exercise(
    'pushup',
    'Flexiones',
    Move.push,
    'Cuerpo recto de la cabeza a los talones. Baja el pecho cerca del suelo y '
        'empuja.',
    hard: true,
  ),
  // Pull
  Exercise(
    'dumbbell_row',
    'Remo con mancuerna',
    Move.pull,
    'Con una mano apoyada en una silla o banco, lleva la mancuerna a la '
        'cadera, con el codo cerca del cuerpo.',
    places: _weights,
    eachSide: true,
  ),
  Exercise(
    'lat_pulldown',
    'Jalón al pecho',
    Move.pull,
    'Lleva la barra a la parte alta del pecho bajando los codos, sin '
        'balancearte.',
    places: _gym,
  ),
  Exercise(
    'cable_row',
    'Remo sentado en polea',
    Move.pull,
    'Lleva el agarre al abdomen juntando los omóplatos y regresa despacio.',
    places: _gym,
  ),
  Exercise(
    'bent_row',
    'Remo inclinado a dos manos',
    Move.pull,
    'Inclina el tronco con la espalda recta y lleva ambas mancuernas a la '
        'cadera.',
    places: _dumbbells,
  ),
  Exercise(
    'backpack_row',
    'Remo con mochila',
    Move.pull,
    'Pon libros en una mochila. Inclina el tronco con la espalda recta y '
        'llévala al abdomen.',
    places: _home,
  ),
  Exercise(
    'superman',
    'Superman',
    Move.pull,
    'Boca abajo, levanta un poco los brazos y las piernas, y baja despacio.',
    places: _noGym,
  ),
  // Shoulders
  Exercise(
    'shoulder_press',
    'Press de hombros con mancuernas',
    Move.shoulders,
    'Empuja las mancuernas sobre la cabeza sin arquear la espalda.',
    places: _weights,
  ),
  Exercise(
    'lateral_raise',
    'Elevaciones laterales',
    Move.shoulders,
    'Con poco peso, sube los brazos a los lados hasta la altura de los '
        'hombros.',
    places: _weights,
  ),
  Exercise(
    'shoulder_taps',
    'Toques de hombro',
    Move.shoulders,
    'Con las manos y las rodillas en el suelo, toca un hombro con la mano '
        'contraria, sin mover la cadera.',
    places: _home,
  ),
  Exercise(
    'arm_circles',
    'Círculos con los brazos',
    Move.shoulders,
    'Brazos abiertos a los lados. Haz círculos pequeños, mitad hacia adelante '
        'y mitad hacia atrás.',
    places: _home,
  ),
  Exercise(
    'pike_pushup',
    'Flexiones en V',
    Move.shoulders,
    'Con la cadera arriba y las manos en el suelo, baja la cabeza hacia las '
        'manos y empuja.',
    places: _noGym,
    hard: true,
  ),
  // Core
  Exercise(
    'plank',
    'Plancha',
    Move.core,
    'Sobre los antebrazos, con el cuerpo recto. Si cuesta, apoya las rodillas.',
    timed: true,
  ),
  Exercise(
    'dead_bug',
    'Bicho muerto',
    Move.core,
    'Boca arriba, estira un brazo y la pierna contraria sin despegar la '
        'espalda del suelo.',
    eachSide: true,
  ),
  Exercise(
    'bird_dog',
    'Perro de caza',
    Move.core,
    'En cuatro apoyos, estira un brazo y la pierna contraria sin girar la '
        'cadera.',
    eachSide: true,
  ),
  Exercise(
    'side_plank',
    'Plancha lateral',
    Move.core,
    'De lado sobre un antebrazo, sube la cadera y mantén el cuerpo recto.',
    timed: true,
    eachSide: true,
    hard: true,
  ),
  // Cardio
  Exercise(
    'walk',
    'Caminata rápida',
    Move.cardio,
    'A un ritmo en el que puedas hablar, pero no cantar.',
    timed: true,
  ),
  Exercise(
    'bike',
    'Bicicleta fija',
    Move.cardio,
    'A un ritmo en el que puedas hablar, pero no cantar.',
    places: _gym,
    timed: true,
  ),
  Exercise(
    'elliptical',
    'Elíptica',
    Move.cardio,
    'Ritmo constante, con la espalda recta.',
    places: _gym,
    timed: true,
  ),
  Exercise(
    'march',
    'Marcha en el sitio',
    Move.cardio,
    'Sube las rodillas y mueve los brazos, a un ritmo en el que puedas hablar.',
    places: _noGym,
    timed: true,
  ),
  Exercise(
    'dance',
    'Bailar',
    Move.cardio,
    'Pon tu música y no pares. Cuenta igual que caminar rápido.',
    places: _noGym,
    timed: true,
  ),
  Exercise(
    'jog',
    'Trote suave',
    Move.cardio,
    'Alterna dos minutos de trote y uno caminando, hasta completar el tiempo.',
    timed: true,
    hard: true,
    impact: true,
  ),
  // Mobility
  Exercise(
    'cat_cow',
    'Gato y vaca',
    Move.mobility,
    'En cuatro apoyos, arquea y redondea la espalda al ritmo de tu '
        'respiración.',
    timed: true,
  ),
  Exercise(
    'hip_stretch',
    'Estiramiento de cadera',
    Move.mobility,
    'Con una rodilla en el suelo, lleva la cadera adelante con el tronco '
        'recto.',
    timed: true,
    eachSide: true,
  ),
  Exercise(
    'hamstring',
    'Estiramiento de piernas por detrás',
    Move.mobility,
    'Sentado, estira una pierna e inclínate hacia ella con la espalda recta.',
    timed: true,
    eachSide: true,
  ),
  Exercise(
    'chest_stretch',
    'Estiramiento de pecho',
    Move.mobility,
    'Apoya el antebrazo en el marco de una puerta y gira el cuerpo despacio.',
    timed: true,
    eachSide: true,
  ),
  Exercise(
    'child_pose',
    'Postura del niño',
    Move.mobility,
    'Siéntate sobre los talones y estira los brazos al frente.',
    timed: true,
  ),
  Exercise(
    'ankles',
    'Movilidad de tobillos',
    Move.mobility,
    'Con un pie adelante, lleva la rodilla sobre la punta sin levantar el '
        'talón.',
    timed: true,
    eachSide: true,
  ),
];
