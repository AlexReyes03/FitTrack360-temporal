import 'package:fit_track_360/features/meals/domain/macros.dart';
import 'package:fit_track_360/features/meals/domain/meal_item.dart';
import 'package:fit_track_360/features/meals/domain/meal_item_input.dart';
import 'package:flutter_test/flutter_test.dart';

MealItemInput _input({
  String name = 'Avena',
  String portion = '100',
  String kcal = '389',
  String protein = '16.9',
  String carbs = '66.3',
  String fat = '6.9',
}) => MealItemInput(
  name: name,
  portion: portion,
  kcal: kcal,
  protein: protein,
  carbs: carbs,
  fat: fat,
);

void main() {
  group('parseNonNegativeNumber', () {
    test('acepta enteros y decimales con punto o coma', () {
      expect(parseNonNegativeNumber('150'), 150);
      expect(parseNonNegativeNumber(' 12.5 '), 12.5);
      expect(parseNonNegativeNumber('12,5'), 12.5);
      expect(parseNonNegativeNumber('0'), 0);
      expect(parseNonNegativeNumber('.5'), 0.5);
      expect(parseNonNegativeNumber('5.'), 5);
    });

    test('rechaza formatos que double.tryParse sí aceptaría', () {
      for (final raw in [
        '350-5',
        '-1',
        '1e3',
        'NaN',
        'Infinity',
        '7avena',
        '1.2.3',
        '1,2,3',
        '+5',
        '',
        ' ',
        '.',
      ]) {
        expect(parseNonNegativeNumber(raw), isNull, reason: raw);
      }
    });
  });

  group('MacroEnergy', () {
    test('estima kcal con 4/4/9 kcal por gramo', () {
      const macros = Macros(kcal: 0, proteinG: 10, carbsG: 20, fatG: 5);
      expect(MacroEnergy.expectedKcal(macros), 165);
    });

    test('tolera ±20 kcal o ±20 %, lo que sea mayor', () {
      expect(MacroEnergy.toleranceFor(50), 20);
      expect(MacroEnergy.toleranceFor(1000), 200);
    });

    test('sin macros capturados no exige coherencia', () {
      expect(
        MacroEnergy.isCoherent(
          const Macros(kcal: 153, proteinG: 0, carbsG: 0, fatG: 0),
        ),
        isTrue,
      );
    });

    test('alimentos reales de USDA pasan; 89 kcal con 3000 g de C no', () {
      const almendras = Macros(kcal: 579, proteinG: 21, carbsG: 22, fatG: 50);
      const brocoli = Macros(kcal: 34, proteinG: 2.8, carbsG: 6.6, fatG: 0.4);
      const qa = Macros(kcal: 89, proteinG: 0, carbsG: 3000, fatG: 0);
      expect(MacroEnergy.isCoherent(almendras), isTrue);
      expect(MacroEnergy.isCoherent(brocoli), isTrue);
      expect(MacroEnergy.isCoherent(qa), isFalse);
    });
  });

  group('MealItemInput.validate', () {
    test('valores válidos devuelven porción y macros parseados', () {
      final check = _input(name: ' Avena ').validate();

      expect(check.isValid, isTrue);
      expect(check.errors, isEmpty);
      expect(check.name, 'Avena');
      expect(check.portionG, 100);
      expect(
        check.macros,
        const Macros(kcal: 389, proteinG: 16.9, carbsG: 66.3, fatG: 6.9),
      );
    });

    test('macros vacíos cuentan como 0 g', () {
      final check = _input(protein: '', carbs: ' ', fat: '').validate();
      expect(check.isValid, isTrue);
      expect(
        check.macros,
        const Macros(kcal: 389, proteinG: 0, carbsG: 0, fatG: 0),
      );
    });

    test('cada campo obligatorio vacío tiene su propio error', () {
      final check = _input(name: ' ', portion: '', kcal: '').validate();

      expect(
        check.errorFor(MealItemField.name),
        'Escribe el nombre del alimento.',
      );
      expect(
        check.errorFor(MealItemField.portion),
        'Escribe la porción en gramos.',
      );
      expect(check.errorFor(MealItemField.kcal), 'Escribe las calorías.');
      expect(check.macros, isNull);
    });

    test('«350-5» en calorías es un número mal formado', () {
      final check = _input(kcal: '350-5').validate();
      expect(check.isValid, isFalse);
      expect(
        check.errorFor(MealItemField.kcal),
        'Escribe un número válido, por ejemplo 150 o 12.5.',
      );
    });

    test('los negativos tienen un error específico en su campo', () {
      final check = _input(fat: '-2').validate();
      expect(
        check.errorFor(MealItemField.fat),
        'Escribe un número mayor o igual a cero.',
      );
      expect(check.errorFor(MealItemField.kcal), isNull);
    });

    test('la porción debe ser mayor que cero', () {
      final check = _input(portion: '0').validate();
      expect(
        check.errorFor(MealItemField.portion),
        'La porción debe ser mayor que cero.',
      );
    });

    test('la suma de macros no puede superar la porción (caso QA)', () {
      final check = _input(
        portion: '100',
        kcal: '89',
        protein: '',
        carbs: '3000',
        fat: '',
      ).validate();

      expect(check.isValid, isFalse);
      // El error va en el macro más grande, que es el que hay que corregir.
      expect(
        check.errorFor(MealItemField.carbs),
        'Proteína, carbohidratos y grasa suman 3,000 g y la porción es de '
        '100 g. Revisa los valores.',
      );
      // Con la suma inválida no se agrega además el aviso de calorías.
      expect(check.errorFor(MealItemField.kcal), isNull);
    });

    test('macros que suman exactamente la porción son válidos', () {
      final check = _input(
        portion: '10',
        kcal: '40',
        protein: '',
        carbs: '10',
        fat: '',
      ).validate();
      expect(check.isValid, isTrue);
    });

    test('calorías fuera de la tolerancia marcan el campo de calorías', () {
      final check = _input(
        portion: '100',
        kcal: '89',
        protein: '20',
        carbs: '30',
        fat: '10',
      ).validate();

      // 20×4 + 30×4 + 10×9 = 290 kcal; 89 está fuera de ±58.
      expect(
        check.errorFor(MealItemField.kcal),
        'Con esos macros serían unas 290 kcal. Revisa las calorías o los '
        'macros.',
      );
    });

    test('calorías dentro de la tolerancia son válidas', () {
      final check = _input(
        portion: '100',
        kcal: '250',
        protein: '20',
        carbs: '30',
        fat: '10',
      ).validate();
      expect(check.isValid, isTrue);
    });
  });

  group('MealItemInput.fromItem y differsFrom', () {
    const arroz = MealItem(
      id: 'i1',
      name: 'Arroz',
      servingG: 150,
      macros: Macros(kcal: 195, proteinG: 4, carbsG: 42, fatG: 0.5),
    );

    test('fromItem escribe los números sin ceros sobrantes', () {
      final input = MealItemInput.fromItem(arroz);
      expect(input.portion, '150');
      expect(input.kcal, '195');
      expect(input.fat, '0.5');
    });

    test('solo cuenta como cambio un texto distinto, ignorando espacios', () {
      final initial = MealItemInput.fromItem(arroz);
      expect(initial.differsFrom(MealItemInput.fromItem(arroz)), isFalse);
      expect(initial.differsFrom(initial.copyWith(name: ' Arroz ')), isFalse);
      expect(initial.differsFrom(initial.copyWith(kcal: '200')), isTrue);
      expect(initial.differsFrom(initial.copyWith(name: 'Arroz rojo')), isTrue);
    });
  });
}
