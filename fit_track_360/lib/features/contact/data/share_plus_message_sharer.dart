import 'dart:ui' show Rect;

import 'package:share_plus/share_plus.dart';

import '../domain/message_sharer.dart';

/// [MessageSharer] sobre `share_plus` (O10): comparte el texto del mensaje con
/// la hoja del sistema. Sin permisos.
class SharePlusMessageSharer implements MessageSharer {
  SharePlusMessageSharer({SharePlus? sharePlus})
    : _share = sharePlus ?? SharePlus.instance;

  final SharePlus _share;

  @override
  Future<void> shareText(String text, {Rect? origin}) async {
    await _share.share(ShareParams(text: text, sharePositionOrigin: origin));
  }
}
