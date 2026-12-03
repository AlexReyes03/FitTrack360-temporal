/// Formatos de números, unidades, fechas y horas en español de México.
///
/// Es la fuente única de formato del copy (glosario en
/// `docs/copy/glosario.md`). Reglas es-MX: coma para miles, punto decimal,
/// fechas «19 abr» / «19 abr 2026», hora en 24 h («7:05», «18:30») y tiempo
/// relativo por día calendario («Hoy», «Ayer», «Hace 3 días»).
///
/// No depende de `intl` para no tocar `pubspec.yaml` mientras hay PRs
/// abiertos sobre él; si después se agrega `intl`, esta clase puede delegar
/// en `NumberFormat`/`DateFormat('es_MX')` sin cambiar su API.
abstract final class AppFormat {
  static const List<String> _months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  /// Signo menos tipográfico (U+2212) del glosario: «−7.3 lb», no «-7.3 lb».
  static const String minus = '\u2212';

  /// Número con separador de miles y hasta [maxDecimals] decimales, sin
  /// ceros sobrantes (`60` en lugar de `60.0`). Los negativos llevan el signo
  /// menos tipográfico [minus] («−1,250.5»).
  static String number(num value, {int maxDecimals = 1}) {
    final fixed = value.toDouble().toStringAsFixed(maxDecimals);
    var negative = fixed.startsWith('-');
    final unsigned = negative ? fixed.substring(1) : fixed;
    final parts = unsigned.split('.');
    var integer = parts[0];
    var decimals = parts.length > 1 ? parts[1] : '';
    decimals = decimals.replaceFirst(RegExp(r'0+$'), '');
    if (RegExp(r'^0*$').hasMatch(integer) && decimals.isEmpty) {
      negative = false;
      integer = '0';
    }
    final grouped = integer.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    final sign = negative ? minus : '';
    return decimals.isEmpty ? '$sign$grouped' : '$sign$grouped.$decimals';
  }

  /// Signo de una diferencia: «+» si sube, [minus] si baja y nada en cero.
  static String signOf(num value) => value > 0 ? '+' : (value < 0 ? minus : '');

  /// Diferencia con signo explícito: «+1,200», «−7.3», «0» (sin «.0» ni
  /// «−0»). El cero que redondea a 0 no lleva signo.
  static String signedNumber(num value, {int maxDecimals = 1}) {
    final text = number(value.abs(), maxDecimals: maxDecimals);
    return text == '0' ? text : '${signOf(value)}$text';
  }

  /// «2,150 kcal» (sin decimales).
  static String kcal(num value) => '${number(value, maxDecimals: 0)} kcal';

  /// «12.5 g».
  static String grams(num value) => '${number(value)} g';

  /// Cantidad con su sustantivo en singular solo para 1: «1 serie»,
  /// «2 series», «0 series». Es la única regla de plural del copy.
  static String count(num value, String singular, String plural) =>
      '${number(value)} ${value == 1 ? singular : plural}';

  /// «1 serie», «2 series» (glosario: «serie», no «set»).
  static String sets(int value) => count(value, 'serie', 'series');

  /// «8,450 / 10,000 pasos».
  static String progress(num current, num goal, {required String unit}) =>
      '${number(current)} / ${number(goal)} $unit';

  /// Lo que falta para una meta. Nunca muestra «Restan 0» ni negativos.
  static String remaining(num current, num goal, {required String unit}) {
    final diff = goal - current;
    if (diff > 0) return 'Restan ${number(diff)} $unit';
    if (diff == 0) return 'Meta alcanzada';
    return 'Excedes la meta por ${number(-diff)} $unit';
  }

  /// «19 abr» (año en curso o contexto que ya lo indica).
  static String shortDate(DateTime value) {
    final local = value.toLocal();
    return '${local.day} ${_months[local.month - 1]}';
  }

  /// «19 abr 2026».
  static String longDate(DateTime value) =>
      '${shortDate(value)} ${value.toLocal().year}';

  /// «19/04/2026». Solo para campos de captura de fecha.
  static String numericDate(DateTime value) {
    final local = value.toLocal();
    return '${_two(local.day)}/${_two(local.month)}/${local.year}';
  }

  /// Hora en 24 h: «7:05», «18:30».
  static String time(DateTime value) {
    final local = value.toLocal();
    return '${local.hour}:${_two(local.minute)}';
  }

  /// «19 abr 2026, 7:05».
  static String dateTime(DateTime value) =>
      '${longDate(value)}, ${time(value)}';

  /// «Hoy», «Ayer», «Hace N días» (hasta 7) y, después o en el futuro, la
  /// fecha larga.
  static String relativeDay(DateTime value, {DateTime? now}) {
    final local = value.toLocal();
    final today = (now ?? DateTime.now()).toLocal();
    final days = DateTime(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime(local.year, local.month, local.day)).inDays;
    if (days == 0) return 'Hoy';
    if (days == 1) return 'Ayer';
    if (days > 1 && days <= 7) return 'Hace $days días';
    return longDate(local);
  }

  /// Día relativo y hora: «Hoy · 3:39», «Ayer · 18:30» y, pasada una semana,
  /// «10 nov 2026 · 7:05». Formato único de Inicio y del historial de Entrenamientos.
  static String relativeDateTime(DateTime value, {DateTime? now}) =>
      '${relativeDay(value, now: now)} · ${time(value)}';

  static String _two(int value) => value.toString().padLeft(2, '0');
}
