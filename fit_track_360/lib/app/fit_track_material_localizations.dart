import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

/// Textos de Material en español de México con un solo ajuste: «Aceptar» en
/// lugar de «ACEPTAR».
///
/// `es_MX` hereda de `es` el `okButtonLabel` en mayúsculas sostenidas, así que
/// los selectores de fecha y hora mostraban «Cancelar» junto a «ACEPTAR».
/// Todo lo demás (meses, «Cancelar», formato de hora `H:mm` de 24 h) es el
/// de `MaterialLocalizationEsMx`.
class FitTrackMaterialLocalizations extends MaterialLocalizationEsMx {
  FitTrackMaterialLocalizations(String localeName)
    : super(
        localeName: localeName,
        fullYearFormat: intl.DateFormat.y(localeName),
        compactDateFormat: intl.DateFormat.yMd(localeName),
        shortDateFormat: intl.DateFormat.yMMMd(localeName),
        mediumDateFormat: intl.DateFormat.MMMEd(localeName),
        longDateFormat: intl.DateFormat.yMMMMEEEEd(localeName),
        yearMonthFormat: intl.DateFormat.yMMMM(localeName),
        shortMonthDayFormat: intl.DateFormat.MMMd(localeName),
        decimalFormat: intl.NumberFormat.decimalPattern(localeName),
        twoDigitZeroPaddedFormat: intl.NumberFormat('00', localeName),
      );

  @override
  String get okButtonLabel => 'Aceptar';

  /// Delegate que reemplaza a `GlobalMaterialLocalizations.delegate`.
  static const LocalizationsDelegate<MaterialLocalizations> delegate =
      _FitTrackMaterialLocalizationsDelegate();
}

class _FitTrackMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _FitTrackMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      GlobalMaterialLocalizations.delegate.isSupported(locale);

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    // Solo es_MX lleva el ajuste; cualquier otro idioma usa el de Flutter.
    if (locale.languageCode != 'es' || locale.countryCode != 'MX') {
      return GlobalMaterialLocalizations.delegate.load(locale);
    }
    // Carga los símbolos de fecha de intl antes de crear los formatos.
    return GlobalMaterialLocalizations.delegate
        .load(locale)
        .then<MaterialLocalizations>(
          (_) => FitTrackMaterialLocalizations(locale.toString()),
        );
  }

  @override
  bool shouldReload(_FitTrackMaterialLocalizationsDelegate old) => false;
}
