import 'package:flutter/material.dart';

/// The sentient six-sided die's deterministic physical effects.
enum DiceEffect {
  none,
  sticky,
  glide,
  shrink,
  grow,
  bounce,
  phase;

  String get displayName => switch (this) {
        DiceEffect.none => 'Normal',
        DiceEffect.sticky => 'Sticky',
        DiceEffect.glide => 'Glide',
        DiceEffect.shrink => 'Shrink',
        DiceEffect.grow => 'Grow',
        DiceEffect.bounce => 'Bounce',
        DiceEffect.phase => 'Phase',
      };

  String get shortDescription => switch (this) {
        DiceEffect.none => 'Standard lab creature physics',
        DiceEffect.sticky => 'High grip, stops fast',
        DiceEffect.glide => 'Low friction, slides far',
        DiceEffect.shrink => 'Tiny & light, fits 0.4-cell gaps',
        DiceEffect.grow => 'Heavy & large, presses heavy plates',
        DiceEffect.bounce => 'Elastic rebounds + speed boost',
        DiceEffect.phase => 'Passes through phase barriers',
      };

  int get pipCount => switch (this) {
        DiceEffect.none => 0,
        DiceEffect.sticky => 1,
        DiceEffect.glide => 2,
        DiceEffect.shrink => 3,
        DiceEffect.grow => 4,
        DiceEffect.bounce => 5,
        DiceEffect.phase => 6,
      };

  Color get color => switch (this) {
        DiceEffect.none => const Color(0xFF4FC3F7),
        DiceEffect.sticky => const Color(0xFF9CCC65),
        DiceEffect.glide => const Color(0xFF80DEEA),
        DiceEffect.shrink => const Color(0xFFFFD54F),
        DiceEffect.grow => const Color(0xFFEF5350),
        DiceEffect.bounce => const Color(0xFFFF8A50),
        DiceEffect.phase => const Color(0xFFBA68C8),
      };

  static DiceEffect fromName(String? raw) {
    return DiceEffect.values.firstWhere(
      (e) => e.name == raw?.toLowerCase(),
      orElse: () => DiceEffect.none,
    );
  }
}

/// Configuration for a level's deterministic dice effect sequence.
class DiceSequenceConfig {
  const DiceSequenceConfig({
    required this.effects,
    this.loop = false,
    this.startWithFirst = false,
    this.timedIntervalSeconds = 0,
  });

  final List<DiceEffect> effects;
  final bool loop;

  /// If true, Run 2 immediately activates [effects[0]] at t=0.
  final bool startWithFirst;

  /// Optional positive interval (in simulation seconds) that also advances the sequence.
  final double timedIntervalSeconds;

  factory DiceSequenceConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const DiceSequenceConfig(effects: []);
    }
    final rawEffects = json['effects'];
    final parsed = <DiceEffect>[];
    if (rawEffects is List) {
      for (final item in rawEffects) {
        final eff = DiceEffect.fromName(item?.toString());
        if (eff != DiceEffect.none) parsed.add(eff);
      }
    }
    return DiceSequenceConfig(
      effects: List.unmodifiable(parsed),
      loop: json['loop'] == true,
      startWithFirst: json['startWithFirst'] == true,
      timedIntervalSeconds: (json['timedIntervalSeconds'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Deterministic sequence state machine (restorable by checkpoints).
class DiceSequence {
  DiceSequence(this.config)
      : index = (config.startWithFirst && config.effects.isNotEmpty) ? 0 : -1;

  final DiceSequenceConfig config;
  int index;

  DiceEffect get current {
    if (index < 0 || index >= config.effects.length) return DiceEffect.none;
    return config.effects[index];
  }

  int peekNextIndex() {
    final len = config.effects.length;
    if (len == 0) return -1;
    final next = index + 1;
    if (next < len) return next;
    return config.loop ? 0 : -1;
  }

  DiceEffect? get nextEffect {
    final ni = peekNextIndex();
    return ni >= 0 ? config.effects[ni] : null;
  }

  DiceEffect? advance() {
    final ni = peekNextIndex();
    if (ni < 0) return null;
    index = ni;
    return config.effects[index];
  }

  void reset() {
    index = (config.startWithFirst && config.effects.isNotEmpty) ? 0 : -1;
  }
}
