import 'package:Cartoria/data/models.dart';
import 'package:Cartoria/util/post_serialization.dart';
import 'package:flutter_test/flutter_test.dart';

Post _post({
  String id = 'p1',
  PostKind kind = PostKind.note,
  String body = '',
  String? title,
  String? url,
  DateTime? createdAt,
}) =>
    Post(
      id: id,
      kind: kind,
      body: body,
      title: title,
      url: url,
      createdAt: createdAt ?? DateTime.utc(2025),
    );

void main() {
  group('postToPlaintextDated edge cases', () {
    test('date is in local time, not UTC', () {
      final d = DateTime(2025, 6, 15, 14, 30);
      final out = postToPlaintextDated(_post(
        body: '<p>x</p>',
        createdAt: d.toUtc(),
      ));
      expect(out, startsWith('[2025-06-15 14:30]'));
    });

    test('midnight formats as 00:00', () {
      final d = DateTime(2025, 1, 1, 0, 0);
      final out = postToPlaintextDated(_post(
        body: '<p>x</p>',
        createdAt: d.toUtc(),
      ));
      expect(out, contains('[2025-01-01 00:00]'));
    });

    test('single-digit hour is zero-padded', () {
      final d = DateTime(2025, 5, 5, 5, 5);
      final out = postToPlaintextDated(_post(
        body: '<p>x</p>',
        createdAt: d.toUtc(),
      ));
      expect(out, contains('[2025-05-05 05:05]'));
    });
  });

  group('postsToPlaintextDated multi-post', () {
    test('three posts keep their order', () {
      final out = postsToPlaintextDated([
        _post(id: 'a', body: '<p>A</p>', createdAt: DateTime.utc(2025, 1, 1)),
        _post(id: 'b', body: '<p>B</p>', createdAt: DateTime.utc(2025, 2, 1)),
        _post(id: 'c', body: '<p>C</p>', createdAt: DateTime.utc(2025, 3, 1)),
      ]);
      final aIdx = out.indexOf('A');
      final bIdx = out.indexOf('B');
      final cIdx = out.indexOf('C');
      expect(aIdx < bIdx && bIdx < cIdx, isTrue);
    });
  });

  group('formatPostDate timezone', () {
    test('round-trips through toLocal', () {
      final utc = DateTime.utc(2025, 6, 15, 12, 0);
      final local = utc.toLocal();
      final out = formatPostDate(utc);
      final expected =
          '${local.year.toString().padLeft(4, '0')}-'
          '${local.month.toString().padLeft(2, '0')}-'
          '${local.day.toString().padLeft(2, '0')} '
          '${local.hour.toString().padLeft(2, '0')}:'
          '${local.minute.toString().padLeft(2, '0')}';
      expect(out, expected);
    });
  });
}