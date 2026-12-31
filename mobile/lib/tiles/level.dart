import 'dart:math';

const columns = 4;
const _together = 0.14;
const _shortest = 0.12;

class Note {
  const Note({required this.midi, required this.start, required this.length});

  Note.fromJson(Map<String, dynamic> json)
    : midi = json['midi'] as int,
      start = (json['start'] as num).toDouble(),
      length = (json['length'] as num).toDouble();

  final int midi;
  final double start;
  final double length;
}

class Tile {
  Tile({required this.first, required this.notes, required this.column});

  final int first;
  final List<Note> notes;
  final int column;

  double get start => notes.first.start;
  double get length => max(_shortest, notes.last.start + notes.last.length - start);
}

class Level {
  Level(this.notes) : tiles = _tiles(notes);

  Level.fromJson(Map<String, dynamic> song)
    : this([
        for (final note in song['notes'] as List<dynamic>)
          Note.fromJson(note as Map<String, dynamic>),
      ]);

  final List<Note> notes;
  final List<Tile> tiles;

  double get end => notes.isEmpty ? 0 : notes.last.start + notes.last.length;

  static List<Tile> _tiles(List<Note> notes) {
    final groups = <(int, List<Note>)>[];
    for (final (index, note) in notes.indexed) {
      if (groups.isNotEmpty && note.start - groups.last.$2.first.start < _together) {
        groups.last.$2.add(note);
      } else {
        groups.add((index, [note]));
      }
    }
    final pitches = {for (final group in groups) group.$2.first.midi}.toList()..sort();
    final tiles = <Tile>[];
    for (final (first, group) in groups) {
      final midi = group.first.midi;
      var column = pitches.indexOf(midi) * columns ~/ max(columns, pitches.length);
      final before = tiles.lastOrNull;
      if (before != null && before.column == column && before.notes.first.midi != midi) {
        final up = midi > before.notes.first.midi;
        column = up == (column < columns - 1) || column == 0 ? column + 1 : column - 1;
      }
      tiles.add(Tile(first: first, notes: group, column: column));
    }
    return tiles;
  }
}
