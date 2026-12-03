import 'dart:ui' show Rect;

import 'package:fit_track_360/features/contact/domain/contact_launcher.dart';
import 'package:fit_track_360/features/contact/domain/contact_picker.dart';
import 'package:fit_track_360/features/contact/domain/message_sharer.dart';

/// Selector falso: devuelve [selection], o lanza si [fails].
class FakeContactPicker implements ContactPicker {
  FakeContactPicker({this.selection, this.fails = false});

  ContactSelection? selection;
  bool fails;
  int calls = 0;

  @override
  Future<ContactSelection?> pickPhone() async {
    calls++;
    if (fails) throw const ContactPickerUnavailableException();
    return selection;
  }
}

/// Lanzador falso: registra las URIs y responde [opens].
class FakeContactLauncher implements ContactLauncher {
  FakeContactLauncher({this.opens = true});

  bool opens;
  final List<({Uri uri, bool appOnly})> opened = [];

  @override
  Future<bool> open(Uri uri, {bool appOnly = false}) async {
    opened.add((uri: uri, appOnly: appOnly));
    return opens;
  }
}

/// Hoja de compartir falsa: registra los textos o lanza [error].
class FakeMessageSharer implements MessageSharer {
  FakeMessageSharer({this.error});

  Object? error;
  final List<String> shared = [];

  @override
  Future<void> shareText(String text, {Rect? origin}) async {
    if (error case final error?) throw error;
    shared.add(text);
  }
}
