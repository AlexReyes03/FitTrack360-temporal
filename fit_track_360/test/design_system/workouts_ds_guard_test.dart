import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Entrenamientos y el tracker ya están en el design system (UX fase B, P6;
/// retoma #246): sus pantallas no deben volver a usar literales de estilo ni
/// overlays, botones o spinners crudos de Material, ni el botón glass privado
/// que reemplazó `SecondaryButton`.
const _dirs = ['lib/features/workouts'];

final Map<String, RegExp> _forbidden = {
  'fontSize literal (usa AppTypography)': RegExp(r'fontSize:\s*\d'),
  'Color(0x…) (usa AppColors)': RegExp(r'\bColor\(\s*0x'),
  'Colors.white.withValues (usa AppColors)': RegExp(
    r'Colors\.white\.withValues\(',
  ),
  'radio fijo (usa AppRadii)': RegExp(r'BorderRadius\.circular\(\s*\d'),
  'AlertDialog (usa GlassDialog)': RegExp(r'\bAlertDialog\('),
  'showDialog (usa showGlassDialog)': RegExp(r'\bshowDialog<?'),
  'showModalBottomSheet (usa showGlassBottomSheet)': RegExp(
    r'\bshowModalBottomSheet<?',
  ),
  'SnackBar crudo (usa showAppSnackBar)': RegExp(
    r'ScaffoldMessenger\.of|\bSnackBar\(',
  ),
  'TextButton suelto (usa TextLink o SecondaryButton)': RegExp(
    r'\bTextButton\(',
  ),
  'spinner crudo (usa RemoteLoadingView o isLoading)': RegExp(
    r'\bCircularProgressIndicator\(',
  ),
  'IconButton crudo (usa PageHeader/GlassBackButton o TrackerIconControl)':
      RegExp(r'\bIconButton\('),
  'TrackerGlassButton (usa SecondaryButton)': RegExp(r'\bTrackerGlassButton\b'),
  'espaciado literal (usa AppSpacing)': RegExp(
    r'SizedBox\((height|width):\s*\d|EdgeInsets\.(all|only|symmetric|fromLTRB)\([^)]*\b\d',
  ),
};

void main() {
  test('Entrenamientos usa solo tokens y componentes del DS', () {
    final hits = <String>[];
    for (final dir in _dirs) {
      final files = Directory(dir)
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));
      for (final file in files) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trimLeft();
          if (line.startsWith('//')) continue;
          for (final rule in _forbidden.entries) {
            if (rule.value.hasMatch(line)) {
              hits.add('${file.path}:${i + 1}  ${rule.key}');
            }
          }
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
