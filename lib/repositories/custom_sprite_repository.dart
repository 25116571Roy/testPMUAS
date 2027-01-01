import '../models/custom_sprite_pack.dart';

/// Persistence contract for the player's global custom sprite overrides (MP-PM-06 DIP).
abstract class CustomSpriteRepository {
  Future<CustomSpritePack> load();
  Future<bool> save(CustomSpritePack pack);
  Future<bool> clear();
}
