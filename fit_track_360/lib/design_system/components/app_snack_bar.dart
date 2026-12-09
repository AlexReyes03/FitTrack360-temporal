import 'package:flutter/material.dart';

import '../tokens/app_spacing.dart';
import 'status_banner.dart';

/// Declara cuánto tapa una barra fija del borde inferior (p. ej. la barra de
/// pestañas del shell) para que [showAppSnackBar] flote por encima de ella.
///
/// [bottomObstruction] se evalúa al mostrar el aviso y devuelve el alto que la
/// barra ocupa por encima del área segura inferior (el SnackBar flotante ya
/// suma esa área por su cuenta). Así el cálculo vive en un solo lugar y
/// ninguna pantalla ajusta márgenes por su cuenta.
class AppSnackBarInsets extends InheritedWidget {
  const AppSnackBarInsets({
    super.key,
    required this.bottomObstruction,
    required super.child,
  });

  final double Function() bottomObstruction;

  /// Alto tapado bajo [context], o 0 si no hay barra fija.
  static double bottomOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppSnackBarInsets>();
    return scope?.bottomObstruction() ?? 0;
  }

  @override
  bool updateShouldNotify(AppSnackBarInsets oldWidget) => false;
}

/// Muestra un aviso efímero flotante con el estilo del DS y reemplaza al que
/// esté visible (no se encolan avisos viejos).
///
/// El fondo, la forma y el texto vienen de `snackBarTheme` en
/// `fitTrackDarkTheme`; [variant] sólo cambia el ícono y el color del texto
/// (misma paleta que [StatusBanner]).
///
/// Dentro del shell ([AppSnackBarInsets]) el aviso se coloca justo encima de
/// la barra de pestañas en vez de taparla.
///
/// Con acción, Flutter deja el aviso abierto hasta que se toque ([persist]
/// por defecto). Pasa `persist: false` cuando la acción es opcional y el aviso
/// debe expirar solo (p. ej. «Deshacer»).
///
/// [messenger] permite mostrar el aviso desde arriba del `MaterialApp` (p. ej.
/// con `scaffoldMessengerKey`), donde [context] no tiene un
/// `ScaffoldMessenger` ancestro. [maxLines] recorta mensajes largos con «…».
ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? showAppSnackBar(
  BuildContext context, {
  required String message,
  StatusBannerVariant variant = StatusBannerVariant.neutral,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
  bool? persist,
  ScaffoldMessengerState? messenger,
  int? maxLines,
}) {
  final target = messenger ?? ScaffoldMessenger.maybeOf(context);
  if (target == null) return null;
  final palette = StatusBannerPalette.of(variant);
  final obstruction = AppSnackBarInsets.bottomOf(context);
  return (target..hideCurrentSnackBar()).showSnackBar(
    SnackBar(
      key: ValueKey('app-snack-bar-${variant.name}'),
      duration: duration,
      persist: persist,
      // El margen solo es válido con avisos flotantes; el tema de la app ya
      // los define así, pero se fija aquí para no depender de él.
      behavior: obstruction > 0 ? SnackBarBehavior.floating : null,
      margin: obstruction > 0
          ? EdgeInsets.fromLTRB(
              AppSpacing.base,
              0,
              AppSpacing.base,
              obstruction + AppSpacing.xs,
            )
          : null,
      content: Row(
        children: [
          ExcludeSemantics(
            child: Icon(palette.icon, color: palette.text, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              maxLines: maxLines,
              overflow: maxLines != null ? TextOverflow.ellipsis : null,
              style: TextStyle(color: palette.text),
            ),
          ),
        ],
      ),
      action: actionLabel != null && onAction != null
          ? SnackBarAction(label: actionLabel, onPressed: onAction)
          : null,
    ),
  );
}
