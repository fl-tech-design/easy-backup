/// Farben für Zustände, die nicht aus dem `ColorScheme` kommen.
///
/// Im dunklen Erscheinungsbild braucht es hellere Töne – `amber.shade900` und
/// `green.shade700` verschwinden sonst auf dunklem Grund.
library;

import 'package:flutter/material.dart';

/// Warnfarbe („nur lesbar", „kein Repository", „kein Ziel zugeordnet").
Color warningColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? Colors.amber.shade400
    : Colors.amber.shade900;

/// Farbe für „bereit" / in Ordnung.
Color okColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? Colors.green.shade400
    : Colors.green.shade700;

/// Farbe für „neu hinzugekommen" (Diff-Zeile `+`, Gruppe „Neu").
Color addedColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? Colors.green.shade300
    : Colors.green.shade800;

/// Farbe für „entfernt" (Diff-Zeile `-`, Gruppe „Gelöscht").
Color removedColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? Colors.red.shade300
    : Colors.red.shade800;
