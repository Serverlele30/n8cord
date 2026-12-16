// Zustand von main.qml (kein .pragma library: gehört zur main.qml-Instanz)
var pages = [];          // Seitenstapel über dem aktuellen Reiter
var slide = null;        // laufende Seiten-Animation
var queue = [];          // Funktionen für root.later()
var chatPage = null;     // die eine, dauerhafte Chat-Seite (hat das Eingabefeld)
var sheetCallback = null;
