import 'package:Cartoria/data/models.dart';
import 'package:Cartoria/util/search_filter_matcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Post _post(String id, {PostKind kind = PostKind.note, List<String> tags = const [], String body = '', DateTime? createdAt}) =>
    Post(
      id: id,
      kind: kind,
      body: body,
      tags: tags,
      createdAt: createdAt ?? DateTime.utc(2025),
    );

void main() {
  group('filterPostIds', () {
    test('empty query, no filters → empty', () {
      expect(filterPostIds([_post('a')], query: ''), isEmpty);
    });

    test('query matches body', () {
      expect(
        filterPostIds(
          [_post('a', body: '<p>hello</p>'), _post('b', body: '<p>bye</p>')],
          query: 'hello',
        ),
        {'a'},
      );
    });

    test('kind filter alone → all posts of that kind', () {
      final posts = [
        _post('a'),
        _post('b', kind: PostKind.bookmark),
        _post('c', kind: PostKind.bookmark),
      ];
      expect(
        filterPostIds(posts, query: '', kindFilter: PostKind.bookmark),
        {'b', 'c'},
      );
    });

    test('tag filter alone → posts with any selected tag', () {
      final posts = [
        _post('a', tags: ['news', 'tech']),
        _post('b', tags: ['cooking']),
        _post('c', tags: []),
      ];
      expect(
        filterPostIds(posts, query: '', tagFilter: {'news', 'cooking'}),
        {'a', 'b'},
      );
    });

    test('kind + tag combined AND-joins', () {
      final posts = [
        _post('a', kind: PostKind.bookmark, tags: ['news']),
        _post('b', kind: PostKind.note, tags: ['news']),
        _post('c', kind: PostKind.bookmark, tags: ['cooking']),
      ];
      expect(
        filterPostIds(
          posts,
          query: '',
          kindFilter: PostKind.bookmark,
          tagFilter: {'news'},
        ),
        {'a'},
      );
    });

    test('date range filter alone → posts in range', () {
      final posts = [
        _post('a', createdAt: DateTime.utc(2025, 1, 15)),
        _post('b', createdAt: DateTime.utc(2025, 3, 1)),
      ];
      expect(
        filterPostIds(
          posts,
          query: '',
          dateRange: DateTimeRange(
            start: DateTime.utc(2025, 1, 1),
            end: DateTime.utc(2025, 1, 31),
          ),
        ),
        {'a'},
      );
    });

    test('query + kind + tag all combine', () {
      final posts = [
        _post('a',
            kind: PostKind.bookmark, tags: ['news'], body: '<p>headline</p>'),
        _post('b',
            kind: PostKind.bookmark, tags: ['news'], body: '<p>sports</p>'),
        _post('c',
            kind: PostKind.note, tags: ['news'], body: '<p>headline</p>'),
      ];
      expect(
        filterPostIds(
          posts,
          query: 'headline',
          kindFilter: PostKind.bookmark,
          tagFilter: {'news'},
        ),
        {'a'},
      );
    });
  });
}