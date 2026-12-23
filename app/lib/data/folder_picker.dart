import 'package:file_selector/file_selector.dart';

/// Ordner-Auswahl des Betriebssystems (Ticket #3, Schritt 2).
///
/// Hinter einer Schnittstelle, weil `file_selector` Plattform-Code aufruft –
/// in `flutter test` gibt es keinen Dialog. Tests setzen eine eigene
/// Implementierung ein, die UI bleibt unverändert.
abstract interface class FolderPicker {
  /// Liefert den gewählten Ordner als absoluten Pfad
  /// oder `null`, wenn der Dialog abgebrochen wurde.
  Future<String?> pickFolder();
}

/// Echte Ordner-Auswahl über `file_selector` (Windows und Linux gleich).
class FileSelectorFolderPicker implements FolderPicker {
  const FileSelectorFolderPicker();

  @override
  Future<String?> pickFolder() =>
      getDirectoryPath(confirmButtonText: 'Ordner wählen');
}
