class AppRadii {
  AppRadii._();

  static const double card = 24;
  static const double inner = 18;
  static const double option = 14;
  static const double nps = 12;
  static const double input = 14;
  static const double badge = 8;
  static const double checkbox = 6.4;
  static const double pill = 999;
  static const double banner = 14;

  /// Radio común de los estados remotos (carga, vacío y error): los tres
  /// comparten la geometría de la tarjeta para que no «salten» al cambiar.
  static const double state = card;
}
