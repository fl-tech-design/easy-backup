import 'dart:io';

/// Verzeichnis für die lokalen Einstellungen der App (`easy_backup`).
///
/// * Windows: `%APPDATA%\easy_backup`
/// * Linux/macOS: `$XDG_CONFIG_HOME/easy_backup` bzw. `~/.config/easy_backup`
///
/// Fehlen die Umgebungsvariablen, wird das temporäre Verzeichnis genutzt –
/// die App stürzt dann nicht ab, die Ablage überlebt aber keinen
/// Systemneustart.
Directory configDirectory() {
  final env = Platform.environment;
  final separator = Platform.pathSeparator;
  const appDirName = 'easy_backup';

  if (Platform.isWindows) {
    final base = env['APPDATA'] ?? env['USERPROFILE'];
    if (base != null && base.isNotEmpty) {
      return Directory('$base$separator$appDirName');
    }
  } else {
    final xdg = env['XDG_CONFIG_HOME'];
    final home = env['HOME'];
    final String? base;
    if (xdg != null && xdg.isNotEmpty) {
      base = xdg;
    } else if (home != null && home.isNotEmpty) {
      base = '$home$separator.config';
    } else {
      base = null;
    }
    if (base != null) {
      return Directory('$base$separator$appDirName');
    }
  }

  return Directory(
    '${Directory.systemTemp.path}$separator$appDirName',
  );
}

/// Datei im Einstellungsverzeichnis der App.
File configFile(String fileName) {
  final separator = Platform.pathSeparator;
  return File('${configDirectory().path}$separator$fileName');
}
