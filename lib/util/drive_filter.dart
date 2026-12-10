import '../data/models.dart';

enum DriveFilter { all, unused, local, offloaded }

bool driveFileMatchesFilter(
  DriveFile file, {
  required DriveFilter filter,
  required Set<String> offloadedIds,
  required Set<String> usedFileIds,
}) {
  switch (filter) {
    case DriveFilter.all:
      return true;
    case DriveFilter.unused:
      return !usedFileIds.contains(file.id);
    case DriveFilter.local:
      return !offloadedIds.contains(file.id) && !file.isMissing;
    case DriveFilter.offloaded:
      return offloadedIds.contains(file.id);
  }
}