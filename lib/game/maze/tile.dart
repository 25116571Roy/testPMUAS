/// Base grid tile types in a [MazeMap].
enum TileType {
  floor,
  wall,
  pit,
  plate,
  door,
  exit,
  spawn,
  hazard;

  bool get isSolid => this == TileType.wall;

  static TileType fromChar(String ch) {
    return switch (ch) {
      '#' => TileType.wall,
      '~' => TileType.pit,
      'E' => TileType.exit,
      'S' => TileType.spawn,
      'P' => TileType.plate,
      'D' => TileType.door,
      'H' => TileType.hazard,
      _ => TileType.floor,
    };
  }
}
