import 'package:Cartoria/data/models.dart';
import 'package:Cartoria/util/advanced_fields_validation.dart';
import 'package:flutter_test/flutter_test.dart';

Post _post(
  String id, {
  String? parentId,
}) =>
    Post(
      id: id,
      kind: PostKind.note,
      body: '',
      parentId: parentId,
      createdAt: DateTime.utc(2025),
    );

AdvancedFieldError? _validate({
  String postId = 'target',
  String spaceId = 's1',
  String parentId = '',
  String quotedPostId = '',
  String quotedSpaceId = '',
  Map<String, Post> posts = const {},
  Map<String, String> spaceOfPost = const {},
  Set<String> spaces = const {'s1', 's2'},
}) =>
    validateAdvancedFields(
      postId: postId,
      spaceId: spaceId,
      parentId: parentId,
      quotedPostId: quotedPostId,
      quotedSpaceId: quotedSpaceId,
      findPost: (id) => posts[id],
      spaceOfPost: (id) => spaceOfPost[id],
      spaceExists: (id) => spaces.contains(id),
    );

void main() {
  group('validateAdvancedFields — parent', () {
    test('all fields empty → valid', () {
      expect(_validate(), isNull);
    });

    test('valid parent → valid', () {
      expect(
        _validate(
          parentId: 'p1',
          posts: {'p1': _post('p1')},
          spaceOfPost: {'p1': 's1'},
        ),
        isNull,
      );
    });

    test('parent is self → parentSelf', () {
      expect(
        _validate(postId: 'p1', parentId: 'p1'),
        AdvancedFieldError.parentSelf,
      );
    });

    test('parent does not exist → parentNotFound', () {
      expect(
        _validate(parentId: 'ghost'),
        AdvancedFieldError.parentNotFound,
      );
    });

    test('parent in different space → parentWrongSpace', () {
      expect(
        _validate(
          parentId: 'p1',
          posts: {'p1': _post('p1')},
          spaceOfPost: {'p1': 's2'},
        ),
        AdvancedFieldError.parentWrongSpace,
      );
    });

    test('parent would create a 2-level cycle → parentCycle', () {
      // A → B, setting B's parent to A while A's parent is B.
      // Actually: target = A. Proposed parent = B. B.parent = A → cycle.
      expect(
        _validate(
          postId: 'A',
          parentId: 'B',
          posts: {
            'A': _post('A'),
            'B': _post('B', parentId: 'A'),
          },
          spaceOfPost: {'A': 's1', 'B': 's1'},
        ),
        AdvancedFieldError.parentCycle,
      );
    });

    test('parent creates 3-level cycle → parentCycle', () {
      // A → B → C, and we set A's parent to C.
      expect(
        _validate(
          postId: 'A',
          parentId: 'C',
          posts: {
            'A': _post('A'),
            'B': _post('B', parentId: 'A'),
            'C': _post('C', parentId: 'B'),
          },
          spaceOfPost: {'A': 's1', 'B': 's1', 'C': 's1'},
        ),
        AdvancedFieldError.parentCycle,
      );
    });

    test('pre-existing cycle does not deadlock the walk', () {
      // X → Y → X (broken data), setting target's parent to X.
      // The walk from X visits X, Y, then cycles — visited set breaks
      // it and returns without finding the target → parentNotFound
      // (the existing cycle hides X/Y but not the target post).
      expect(
        _validate(
          postId: 'target',
          parentId: 'X',
          posts: {
            'X': _post('X', parentId: 'Y'),
            'Y': _post('Y', parentId: 'X'),
          },
          spaceOfPost: {'X': 's1', 'Y': 's1'},
        ),
        isNull,
      );
    });
  });

  group('validateAdvancedFields — quoted', () {
    test('quoted post in same space → valid', () {
      expect(
        _validate(
          quotedPostId: 'q1',
          posts: {'q1': _post('q1')},
          spaceOfPost: {'q1': 's1'},
        ),
        isNull,
      );
    });

    test('quoted post in another space with quotedSpaceId → valid', () {
      expect(
        _validate(
          quotedPostId: 'q1',
          quotedSpaceId: 's2',
          posts: {'q1': _post('q1')},
          spaceOfPost: {'q1': 's2'},
        ),
        isNull,
      );
    });

    test('quoted post does not exist → quotedNotFound', () {
      expect(
        _validate(quotedPostId: 'ghost'),
        AdvancedFieldError.quotedNotFound,
      );
    });

    test('quoted post in a different space than quotedSpaceId → quotedNotFound', () {
      expect(
        _validate(
          quotedPostId: 'q1',
          quotedSpaceId: 's2',
          posts: {'q1': _post('q1')},
          spaceOfPost: {'q1': 's1'},
        ),
        AdvancedFieldError.quotedNotFound,
      );
    });

    test('quotedSpaceId without quotedPostId → quotedSpaceMissing', () {
      expect(
        _validate(quotedSpaceId: 's2'),
        AdvancedFieldError.quotedSpaceMissing,
      );
    });

    test('quotedSpaceId does not exist → quotedSpaceNotFound', () {
      expect(
        _validate(
          quotedPostId: 'q1',
          quotedSpaceId: 'ghost',
          posts: {'q1': _post('q1')},
          spaceOfPost: {'q1': 'ghost'},
        ),
        AdvancedFieldError.quotedSpaceNotFound,
      );
    });
  });

  group('validateAdvancedFields — combined', () {
    test('valid parent and valid quoted in different space → valid', () {
      expect(
        _validate(
          parentId: 'p1',
          quotedPostId: 'q1',
          quotedSpaceId: 's2',
          posts: {
            'p1': _post('p1'),
            'q1': _post('q1'),
          },
          spaceOfPost: {'p1': 's1', 'q1': 's2'},
        ),
        isNull,
      );
    });

    test('invalid parent short-circuits before quoted check', () {
      // Parent is bad, quoted is also bad. Parent error wins.
      expect(
        _validate(
          parentId: 'ghost',
          quotedPostId: 'ghost2',
        ),
        AdvancedFieldError.parentNotFound,
      );
    });
  });
}