class Song {
  Song.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      title = json['title'] as String,
      composer = json['composer'] as String;

  final int id;
  final String title;
  final String composer;
}

class RankingRow {
  RankingRow.fromJson(Map<String, dynamic> json)
    : rank = json['rank'] as int,
      username = json['username'] as String,
      points = json['points'] as int;

  final int rank;
  final String username;
  final int points;
}

class ScoreEntry {
  ScoreEntry.fromJson(Map<String, dynamic> json)
    : song = json['song'] as String,
      mode = json['mode'] as String,
      points = json['points'] as int,
      accuracy = json['accuracy'] as int,
      createdAt = DateTime.parse(json['created_at'] as String).toLocal();

  final String song;
  final String mode;
  final int points;
  final int accuracy;
  final DateTime createdAt;
}
