import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../design_system/components/glass_bottom_sheet.dart';

/// Hoja glass «Cámara / Galería» para elegir el origen de una foto de
/// progreso. Devuelve `null` si se cierra sin elegir.
///
/// [showGlassBottomSheet] la abre en el navigator raíz, así la hoja y su scrim
/// cubren la barra inferior del shell y no se puede cambiar de pestaña con la
/// hoja abierta (#255).
Future<ImageSource?> showPhotoSourceSheet(BuildContext context) {
  return showGlassBottomSheet<ImageSource>(
    context: context,
    title: 'Foto de progreso',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSheetAction(
          icon: Icons.photo_camera_outlined,
          label: 'Cámara',
          onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
        ),
        GlassSheetAction(
          icon: Icons.photo_library_outlined,
          label: 'Galería',
          onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
        ),
      ],
    ),
  );
}
