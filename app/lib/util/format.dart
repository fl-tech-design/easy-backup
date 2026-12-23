/// Anzeige-Formatierung – bewusst ohne Fremdpaket (kein `intl`).
///
/// Die API liefert Größen als ganze Bytes und Zeiten als ISO-8601 in UTC
/// (`docs/api.md`, Abschnitt „Konventionen"). Umgerechnet wird erst hier.
library;

const List<String> _byteUnits = <String>['B', 'KiB', 'MiB', 'GiB', 'TiB', 'PiB'];

/// Formatiert eine Byte-Zahl deutsch, z. B. `1,82 TiB`.
///
/// `null` bedeutet laut API-Vertrag „unbekannt" und wird **nicht** als 0
/// dargestellt. Negative Werte sind kein gültiger Messwert und gelten
/// ebenfalls als unbekannt.
String formatBytes(int? bytes) {
  if (bytes == null || bytes < 0) {
    return 'unbekannt';
  }
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < _byteUnits.length - 1) {
    value /= 1024;
    unit++;
  }
  if (unit == 0) {
    return '${value.toStringAsFixed(0)} ${_byteUnits[unit]}';
  }
  var text = value.toStringAsFixed(2);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return '${text.replaceAll('.', ',')} ${_byteUnits[unit]}';
}

/// Formatiert einen Zeitstempel in der lokalen Zeitzone,
/// z. B. `23.12.2026 16:09`. `null` → „unbekannt".
String formatTimestamp(DateTime? time) {
  if (time == null) {
    return 'unbekannt';
  }
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Formatiert eine Dauer deutsch, z. B. `11 min 31 s`.
///
/// `null` und negative Werte gelten als unbekannt und werden **nicht** als
/// `0 s` dargestellt.
String formatDuration(int? milliseconds) {
  if (milliseconds == null || milliseconds < 0) {
    return 'unbekannt';
  }
  final totalSeconds = (milliseconds / 1000).round();
  if (totalSeconds < 60) {
    return '$totalSeconds s';
  }
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  if (minutes < 60) {
    return '$minutes min $seconds s';
  }
  final hours = minutes ~/ 60;
  return '$hours h ${minutes % 60} min';
}

