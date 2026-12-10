import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../data/models.dart';
import '../../data/store.dart';

Future<DateTimeRange?> showDateRangeCalendar(
  BuildContext context, {
  required VaultStore store,
  required Space space,
  DateTimeRange? initial,
}) {
  return Navigator.push<DateTimeRange>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _DateRangeCalendar(
        store: store,
        space: space,
        initial: initial,
      ),
    ),
  );
}

class _DateRangeCalendar extends StatefulWidget {
  final VaultStore store;
  final Space space;
  final DateTimeRange? initial;
  const _DateRangeCalendar({
    required this.store,
    required this.space,
    this.initial,
  });

  @override
  State<_DateRangeCalendar> createState() => _DateRangeCalendarState();
}

class _DateRangeCalendarState extends State<_DateRangeCalendar> {
  static const int _monthsBefore = 24;
  static const int _monthsAfter = 24;

  final ItemScrollController _monthScroll = ItemScrollController();
  late DateTimeRange? _range;
  DateTime? _pendingStart;
  late DateTime _anchor;
  late int _initialIndex;
  late int _itemCount;
  late final Map<String, String> _thumbByDay;
  final Map<String, Future<Uint8List?>> _thumbFutures = {};

  @override
  void initState() {
    super.initState();
    _range = widget.initial;
    final now = DateTime.now();
    final oldest = DateTime(now.year, now.month - _monthsBefore, 1);
    _anchor = DateTime(oldest.year, oldest.month, 1);
    final nowMonth = DateTime(now.year, now.month, 1);
    _initialIndex = (nowMonth.year - _anchor.year) * 12 +
        (nowMonth.month - _anchor.month);
    _itemCount = _monthsBefore + _monthsAfter + 1;
    _thumbByDay = _computeThumbnails();
  }

  Map<String, String> _computeThumbnails() {
    final map = <String, String>{};
    for (final f in widget.store.filesForSpace(widget.space.id)) {
      final ext =
          f.name.contains('.') ? f.name.split('.').last.toLowerCase() : '';
      if (!const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'heic'}.contains(ext)) {
        continue;
      }
      map.putIfAbsent(_keyFor(f.createdAt.toLocal()), () => f.id);
    }
    return map;
  }

  /// One future per day that has an image. `FutureBuilder` uses this
  /// exact future instance across rebuilds so the fetch happens once
  /// and the resolved bytes stay put — the previous prefetch-loop
  /// approach raced with the first build and cells flashed empty.
  Future<Uint8List?> _thumbFor(String dayKey) {
    if (!_thumbByDay.containsKey(dayKey)) return Future.value(null);
    return _thumbFutures.putIfAbsent(dayKey, () async {
      try {
        return await widget.store
            .readImageThumbnail(widget.space.id, _thumbByDay[dayKey]!)
            .timeout(const Duration(seconds: 10));
      } catch (e) {
        debugPrint('Thumb fetch failed for $dayKey: $e');
        return null;
      }
    });
  }

  void _onDayTap(DateTime day) {
    final tapped = DateTime(day.year, day.month, day.day);
    setState(() {
      if (_pendingStart == null) {
        _pendingStart = tapped;
        _range = DateTimeRange(start: tapped, end: tapped);
      } else {
        final start = _pendingStart!;
        _pendingStart = null;
        _range = start.isBefore(tapped)
            ? DateTimeRange(start: start, end: tapped)
            : DateTimeRange(start: tapped, end: start);
      }
    });
  }

  String _keyFor(DateTime day) =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();

    String headerText = 'Select a range';
    if (_pendingStart != null) {
      headerText =
          '${DateFormat.yMMMMd(locale).format(_pendingStart!)} – …';
    } else if (_range != null) {
      headerText =
          '${DateFormat.yMMMMd(locale).format(_range!.start)} – '
          '${DateFormat.yMMMMd(locale).format(_range!.end)}';
    }

    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(
          _pendingStart == null && _range == null
              ? 'Pick a date range'
              : 'Date range',
        ),
        actions: [
          if (_range != null || _pendingStart != null)
            TextButton(
              onPressed: () => setState(() {
                _range = null;
                _pendingStart = null;
              }),
              child: const Text('Clear'),
            ),
          TextButton(
            onPressed: () {
              if (_range == null) return;
              Navigator.pop(context, _range);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Text(
              headerText,
              style: theme.textTheme.titleMedium?.copyWith(
                color: (_range != null || _pendingStart != null)
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Center(
            child: SizedBox(
              width: 336,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: _WeekdayRow(),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: ScrollablePositionedList.builder(
              initialScrollIndex: _initialIndex,
              initialAlignment: 0.0,
              itemScrollController: _monthScroll,
              itemCount: _itemCount,
              itemBuilder: (context, i) {
                final month = DateTime(_anchor.year, _anchor.month + i, 1);
                return Center(
                  child: SizedBox(
                    width: 336,
                    child: _MonthBlock(
                      month: month,
                      range: _range,
                      pendingStart: _pendingStart,
                      thumbFor: (DateTime day) => _thumbFor(_keyFor(day)),
                      onDayTap: _onDayTap,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekdayRow extends StatelessWidget {
  const _WeekdayRow();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final fmt = DateFormat.E(locale);
    final days = List.generate(7, (i) => fmt.format(DateTime(2024, 1, 1 + i)));
    return Row(
      children: [
        for (final d in days)
          Expanded(
            child: Center(
              child: Text(
                d,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MonthBlock extends StatelessWidget {
  final DateTime month;
  final DateTimeRange? range;
  final DateTime? pendingStart;
  final Future<Uint8List?> Function(DateTime day) thumbFor;
  final void Function(DateTime day) onDayTap;

  const _MonthBlock({
    required this.month,
    required this.range,
    required this.pendingStart,
    required this.thumbFor,
    required this.onDayTap,
  });

  static bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final monthLabel = DateFormat.yMMMM(locale).format(month);
    final first = DateTime(month.year, month.month, 1);
    final firstColumn = (first.weekday + 6) % 7;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final rowCount = ((firstColumn + daysInMonth) / 7).ceil();

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Text(monthLabel, style: theme.textTheme.titleSmall),
          ),
          for (var row = 0; row < rowCount; row++)
            LayoutBuilder(
              builder: (context, constraints) {
                final cellW = constraints.maxWidth / 7;
                return SizedBox(
                  height: cellW,
                  child: _buildRow(
                    context,
                    row,
                    firstColumn,
                    daysInMonth,
                    cellW,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    int row,
    int firstColumn,
    int daysInMonth,
    double cellW,
  ) {
    final theme = Theme.of(context);
    final cells = <Widget>[];
    int? bandFirstCol;
    int? bandLastCol;
    bool startInRow = false;
    bool endInRow = false;

    for (var col = 0; col < 7; col++) {
      final dayNum = row * 7 + col - firstColumn + 1;
      if (dayNum < 1 || dayNum > daysInMonth) {
        cells.add(const Expanded(child: SizedBox.shrink()));
        continue;
      }
      final day = DateTime(month.year, month.month, dayNum);
      final inRange = range != null &&
          !day.isBefore(range!.start) &&
          !day.isAfter(range!.end);
      if (inRange) {
        bandFirstCol ??= col;
        bandLastCol = col;
        if (_same(day, range!.start)) startInRow = true;
        if (_same(day, range!.end)) endInRow = true;
      }
      cells.add(
        Expanded(
          child: AspectRatio(
            aspectRatio: 1,
            child: _DayCell(
              day: day,
              range: range,
              pendingStart: pendingStart,
              thumbFuture: thumbFor(day),
              onDayTap: onDayTap,
              theme: theme,
              same: _same,
            ),
          ),
        ),
      );
    }

    Widget content = Row(children: cells);

    if (bandFirstCol != null &&
        bandLastCol != null &&
        (startInRow || endInRow || bandFirstCol != bandLastCol)) {
      final leftEdge = bandFirstCol * cellW + (startInRow ? cellW / 2 : 0);
      final rightEdge =
          (bandLastCol + 1) * cellW - (endInRow ? cellW / 2 : 0);
      final bandWidth = rightEdge - leftEdge;
      if (bandWidth > 0.5) {
        final bandHeight = cellW * 0.78;
        content = Stack(
          children: [
            Positioned(
              left: leftEdge,
              width: bandWidth,
              top: (cellW - bandHeight) / 2,
              height: bandHeight,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(bandHeight / 2),
                  border: Border.all(
                    color: theme.colorScheme.primary
                        .withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
              ),
            ),
            content,
          ],
        );
      }
    }
    return content;
  }
}

class _DayCell extends StatelessWidget {
  final DateTime day;
  final DateTimeRange? range;
  final DateTime? pendingStart;
  final Future<Uint8List?> thumbFuture;
  final void Function(DateTime day) onDayTap;
  final ThemeData theme;
  final bool Function(DateTime, DateTime) same;

  const _DayCell({
    required this.day,
    required this.range,
    required this.pendingStart,
    required this.thumbFuture,
    required this.onDayTap,
    required this.theme,
    required this.same,
  });

  @override
  Widget build(BuildContext context) {
    final isEndpoint = (range != null &&
            (same(day, range!.start) || same(day, range!.end))) ||
        (pendingStart != null && same(day, pendingStart!));

    return FutureBuilder<Uint8List?>(
      future: thumbFuture,
      builder: (context, snap) {
        final thumb = snap.data;
        final bg = isEndpoint
            ? theme.colorScheme.primary
            : Colors.transparent;
        final baseFg = isEndpoint
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface;

        Widget inner = Center(
          child: Text(
            '${day.day}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: thumb != null && !isEndpoint ? Colors.white : baseFg,
              fontWeight:
                  isEndpoint ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        );

        if (thumb != null) {
          inner = Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(thumb, fit: BoxFit.cover, gaplessPlayback: true),
              Container(color: Colors.black26),
              inner,
            ],
          );
        }

        return Padding(
          padding: const EdgeInsets.all(2),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => onDayTap(day),
              customBorder: const CircleBorder(),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: bg,
                ),
                clipBehavior: Clip.antiAlias,
                child: inner,
              ),
            ),
          ),
        );
      },
    );
  }
}