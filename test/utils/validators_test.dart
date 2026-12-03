import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/utils/validators.dart';

void main() {
  group('Validators (MP-PM-06 Latihan 5)', () {
    test('sanitize strips HTML/script tags and trims whitespace', () {
      expect(Validators.sanitize('  <script>alert(1)</script>Subject-01  '), 'alert(1)Subject-01');
      expect(Validators.sanitize('  <b>LabRat</b>  '), 'LabRat');
    });

    test('validateSubjectName rejects empty, short, unsafe tags, and special chars', () {
      expect(Validators.validateSubjectName(''), isNotNull);
      expect(Validators.validateSubjectName('AB'), isNotNull);
      expect(Validators.validateSubjectName('<script>x</script>'), isNotNull);
      expect(Validators.validateSubjectName('Sub@123!'), isNotNull);
      expect(Validators.validateSubjectName('Subject-01'), isNull);
      expect(Validators.validateSubjectName('Lab Creature_7'), isNull);
    });

    test('validateSubjectTag rejects invalid tags and accepts valid lab tags', () {
      expect(Validators.validateSubjectTag(''), isNotNull);
      expect(Validators.validateSubjectTag('A'), isNotNull);
      expect(Validators.validateSubjectTag('<b>LAB</b>'), isNotNull);
      expect(Validators.validateSubjectTag('LAB-A'), isNull);
      expect(Validators.validateSubjectTag('CHAMBER_2'), isNull);
    });
  });
}
