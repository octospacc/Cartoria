import '../data/models.dart';

enum AdvancedFieldError {
  parentSelf,
  parentNotFound,
  parentWrongSpace,
  parentCycle,
  quotedNotFound,
  quotedSpaceMissing,
  quotedSpaceNotFound,
}

/// Validates the proposed advanced fields for editing a post.
///
/// Pure — accepts lookup callbacks instead of a `VaultStore` so it can
/// be unit-tested without constructing a store. The dialog passes the
/// store's methods; tests pass in-memory maps.
///
/// Returns null when the fields are valid, or the first error found.
AdvancedFieldError? validateAdvancedFields({
  required String postId,
  required String spaceId,
  required String parentId,
  required String quotedPostId,
  required String quotedSpaceId,
  required Post? Function(String id) findPost,
  required String? Function(String id) spaceOfPost,
  required bool Function(String id) spaceExists,
}) {
  if (parentId.isNotEmpty) {
    if (parentId == postId) return AdvancedFieldError.parentSelf;
    final parent = findPost(parentId);
    if (parent == null) return AdvancedFieldError.parentNotFound;
    if (spaceOfPost(parentId) != spaceId) {
      return AdvancedFieldError.parentWrongSpace;
    }
    // Cycle: walk up from the proposed parent; must not reach this post.
    final visited = <String>{};
    String? cur = parentId;
    while (cur != null && visited.add(cur)) {
      if (cur == postId) return AdvancedFieldError.parentCycle;
      cur = findPost(cur)?.parentId;
    }
  }

  if (quotedSpaceId.isNotEmpty && quotedPostId.isEmpty) {
    return AdvancedFieldError.quotedSpaceMissing;
  }

  if (quotedPostId.isNotEmpty) {
    if (findPost(quotedPostId) == null) {
      return AdvancedFieldError.quotedNotFound;
    }
    final expectedSpaceId =
        quotedSpaceId.isEmpty ? spaceId : quotedSpaceId;
    if (spaceOfPost(quotedPostId) != expectedSpaceId) {
      return AdvancedFieldError.quotedNotFound;
    }
  }

  if (quotedSpaceId.isNotEmpty && !spaceExists(quotedSpaceId)) {
    return AdvancedFieldError.quotedSpaceNotFound;
  }

  return null;
}