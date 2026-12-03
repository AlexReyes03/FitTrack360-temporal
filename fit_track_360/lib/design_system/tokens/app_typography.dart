import 'package:flutter/material.dart';

import 'app_colors.dart';

class AppTypography {
  AppTypography._();

  static const TextStyle pageTitle = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 32,
    letterSpacing: -0.5,
    color: AppColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 14,
    height: 1.55,
    color: AppColors.textPrimary,
  );

  static const TextStyle cta = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 16,
    color: AppColors.textOnAccent,
  );

  /// Etiqueta de boton secundario glass (p. ej. Continuar con Google).
  static const TextStyle secondaryCta = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 15.5,
    letterSpacing: -0.1,
    color: AppColors.textPrimary,
  );

  /// Texto auxiliar pequeno (separadores, notas).
  static const TextStyle caption = TextStyle(
    fontWeight: FontWeight.w500,
    fontSize: 13,
    letterSpacing: 0.2,
    color: AppColors.textSecondary,
  );

  /// Conteo dentro de la insignia de no leídas (campana de la cabecera).
  /// El color lo pone el `Badge` (`textOnAccent` sobre `accentWhite`).
  static const TextStyle badgeCount = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 10,
  );

  /// Glifo dentro de insignias circulares (monogramas de proveedor).
  static const TextStyle badgeGlyph = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 13,
    height: 1,
    color: AppColors.accentWhite,
  );

  /// Título de pantallas de autenticación (login, registro, recuperar).
  static const TextStyle authTitle = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 28,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );

  /// Cifra protagonista de una tarjeta de métrica (pasos, kcal).
  static const TextStyle metricValue = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 28,
    letterSpacing: -0.6,
    height: 1.1,
    color: AppColors.textPrimary,
  );

  /// Encabezado de bloque destacado (saludo, nombre de perfil, ejercicio).
  static const TextStyle headline = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 22,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );

  /// Título de GlassDialog (confirmaciones, avisos modales).
  static const TextStyle dialogTitle = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 20,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );

  /// Título de estado vacío (RemoteEmptyView): sin datos todavía.
  static const TextStyle emptyStateTitle = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 17,
    color: AppColors.textPrimary,
  );

  /// Título de sección/tarjeta principal de una pantalla.
  static const TextStyle sectionTitle = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 16,
    letterSpacing: -0.2,
    color: AppColors.textPrimary,
  );

  /// Título de un elemento dentro de una tarjeta (fila, tile, ítem de lista).
  static const TextStyle cardTitle = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 15,
    color: AppColors.textPrimary,
  );

  /// Etiqueta de campo o dato secundario con peso (TextField label).
  static const TextStyle label = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 14,
    color: AppColors.textSecondary,
  );

  /// Texto que escribe el usuario dentro de DsTextField.
  static const TextStyle input = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 15.5,
    color: AppColors.textPrimary,
  );

  /// Mensaje de error bajo un campo de texto (DsTextField).
  static const TextStyle fieldError = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 12.5,
    color: AppColors.dangerText,
  );

  /// Metadatos: fechas, unidades, subtítulos cortos.
  static const TextStyle meta = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 12,
    color: AppColors.textSecondary,
  );

  /// Micro texto: overlines en mayúsculas, contadores, leyendas de gráfica.
  ///
  /// En `textSecondary`: a 11 dp, `textMuted` no llega a 4.5:1 sobre una
  /// tarjeta en el brillo del fondo (UX-06, #226).
  static const TextStyle micro = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 11,
    letterSpacing: 0.6,
    color: AppColors.textSecondary,
  );

  /// Etiqueta de destino en la barra de navegación inferior (inactivo).
  ///
  /// 11.5 dp: dentro del rango de 11–12 dp que pide UX-06 (#226). La barra
  /// la escala con el `textScaler` del sistema y solo la reduce, si no cabe,
  /// hasta 11 dp.
  static const TextStyle navLabel = TextStyle(
    fontWeight: FontWeight.w500,
    fontSize: 11.5,
    height: 1.2,
    letterSpacing: -0.2,
    color: AppColors.textSecondary,
  );

  /// Etiqueta de destino seleccionado en la barra inferior.
  static const TextStyle navLabelSelected = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 11.5,
    height: 1.2,
    letterSpacing: -0.2,
    color: AppColors.accentWhite,
  );

  /// Título de StatusBanner/OfflineBanner. Color neutro; las variantes
  /// warning/danger hacen `copyWith(color: AppColors.warningText)`.
  static const TextStyle bannerTitle = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 15,
    color: AppColors.zinc100,
  );

  /// Cuerpo de StatusBanner/OfflineBanner.
  static const TextStyle bannerBody = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 13,
    height: 1.4,
    color: AppColors.zinc100,
  );

  /// Cronómetro de sesión: cifras tabulares para que no "bailen".
  static const TextStyle timer = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 42,
    letterSpacing: 1.2,
    color: AppColors.textPrimary,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}
