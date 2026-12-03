import 'tile.dart';

/// 2D tile grid representing the base architectural layout of a maze.
class MazeMap {
  MazeMap({
    required this.width,
    required this.height,
    required List<List<TileType>> tiles,
  })  : assert(width > 0 && height > 0),
        assert(tiles.length == height),
        _tiles = tiles.map((row) => List<TileType>.from(row)).toList();

  final int width;
  final int height;
  final List<List<TileType>> _tiles;

  factory MazeMap.fromAsciiRows(List<String> rows) {
    if (rows.isEmpty || rows.first.isEmpty) {
      throw ArgumentError('MazeMap rows cannot be empty');
    }
    final height = rows.length;
    final width = rows.fold<int>(0, (max, r) => r.length > max ? r.length : max);
    final grid = List<List<TileType>>.generate(height, (y) {
      final row = rows[y];
      return List<TileType>.generate(width, (x) {
        if (x >= row.length) return TileType.floor;
        return TileType.fromChar(row[x]);
      });
    });
    return MazeMap(width: width, height: height, tiles: grid);
  }

  bool inBounds(int x, int y) => x >= 0 && x < width && y >= 0 && y < height;

  TileType tileAt(int x, int y) {
    if (!inBounds(x, y)) return TileType.wall;
    return _tiles[y][x];
  }

  void setTile(int x, int y, TileType type) {
    if (!inBounds(x, y)) {
      throw RangeError('Tile coordinate ($x, $y) out of bounds ($width x $height)');
    }
    _tiles[y][x] = type;
  }

  List<({int x, int y, TileType type})> findTiles(TileType target) {
    final matches = <({int x, int y, TileType type})>[];
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (_tiles[y][x] == target) {
          matches.add((x: x, y: y, type: target));
        }
      }
    }
    return matches;
  }
}
