import 'package:Cartoria/data/models.dart';
import 'package:Cartoria/util/drive_filter.dart';
import 'package:flutter_test/flutter_test.dart';

DriveFile _file(String id, {bool isMissing = false}) => DriveFile(
      id: id,
      name: '$id.bin',
      sizeBytes: 0,
      createdAt: DateTime.utc(2025),
      isMissing: isMissing,
    );

void main() {
  group('driveFileMatchesFilter', () {
    test('all matches every file', () {
      expect(
        driveFileMatchesFilter(
          _file('f1'),
          filter: DriveFilter.all,
          offloadedIds: {'f1'},
          usedFileIds: {'f1'},
        ),
        isTrue,
      );
      expect(
        driveFileMatchesFilter(
          _file('f1'),
          filter: DriveFilter.all,
          offloadedIds: const {},
          usedFileIds: const {},
        ),
        isTrue,
      );
    });

    test('unused matches files not referenced', () {
      expect(
        driveFileMatchesFilter(
          _file('f1'),
          filter: DriveFilter.unused,
          offloadedIds: const {},
          usedFileIds: const {},
        ),
        isTrue,
      );
      expect(
        driveFileMatchesFilter(
          _file('f1'),
          filter: DriveFilter.unused,
          offloadedIds: const {},
          usedFileIds: {'f1'},
        ),
        isFalse,
      );
    });

    test('local matches files on disk', () {
      expect(
        driveFileMatchesFilter(
          _file('f1'),
          filter: DriveFilter.local,
          offloadedIds: const {},
          usedFileIds: const {},
        ),
        isTrue,
      );
      expect(
        driveFileMatchesFilter(
          _file('f1'),
          filter: DriveFilter.local,
          offloadedIds: {'f1'},
          usedFileIds: const {},
        ),
        isFalse,
      );
      expect(
        driveFileMatchesFilter(
          _file('f1', isMissing: true),
          filter: DriveFilter.local,
          offloadedIds: const {},
          usedFileIds: const {},
        ),
        isFalse,
      );
    });

    test('offloaded matches offloaded ids only', () {
      expect(
        driveFileMatchesFilter(
          _file('f1'),
          filter: DriveFilter.offloaded,
          offloadedIds: {'f1'},
          usedFileIds: const {},
        ),
        isTrue,
      );
      expect(
        driveFileMatchesFilter(
          _file('f1'),
          filter: DriveFilter.offloaded,
          offloadedIds: const {},
          usedFileIds: const {},
        ),
        isFalse,
      );
    });
  });
}