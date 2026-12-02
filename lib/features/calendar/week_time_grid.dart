import 'dart:math' as math;

import 'package:menval/core/calendar/calendar_scope.dart';
import 'package:menval/core/calendar/date_labels.dart';
import 'package:menval/core/text/persian_digits.dart';
import 'package:menval/features/calendar/week_event_layout.dart';
import 'package:menval/features/calendar/calendar_event.dart';
import 'package:menval/features/tasks/data/task.dart';
import 'package:flutter/material.dart';
import 'package:menval/app/press_depth.dart';
import 'package:menval/app/soft.dart';

/// Scrollable, accessible seven-day timetable with real-time positions.
/// This is a view of Menval tasks, not a Google Calendar data import.
class WeekTimeGrid extends StatefulWidget {
  const WeekTimeGrid({
    super.key,
    required this.start,
    required this.tasks,
    required this.selected,
    required this.now,
    required this.onSelectDay,
    required this.onOpenTask,
    this.events = const [],
    this.onOpenEvent,
  });

  final DateTime start;
  final List<Task> tasks;
  final DateTime selected;
  final DateTime now;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<Task> onOpenTask;
  final List<CalendarEvent> events;
  final ValueChanged<CalendarEvent>? onOpenEvent;

  @override
  State<WeekTimeGrid> createState() => _WeekTimeGridState();
}

class _WeekTimeGridState extends State<WeekTimeGrid> {
  static const _gutter = 44.0;
  static const _hourHeight = 48.0;
  late final ScrollController _vertical = ScrollController(
    initialScrollOffset: 8 * _hourHeight,
  );
  final ScrollController _horizontal = ScrollController();
  bool _scrollToSelectedDay = true;

  @override
  void didUpdateWidget(covariant WeekTimeGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.start != widget.start ||
        oldWidget.selected != widget.selected) {
      _scrollToSelectedDay = true;
    }
  }

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scheme = Theme.of(context).colorScheme;
      final settings = CalendarScope.of(context);
      // Keep all seven weekday lanes visible on mobile without horizontal scroll.
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final width = constraints.maxWidth;
      final dayWidth = (width - _gutter) / 7;
      if (_scrollToSelectedDay) {
        _scrollToSelectedDay = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_horizontal.hasClients) return;
          final day = daysBetween(widget.start, widget.selected).clamp(0, 6);
          final target = math.max(0, day - 1) * dayWidth;
          _horizontal.jumpTo(
            target.clamp(0.0, _horizontal.position.maxScrollExtent).toDouble(),
          );
        });
      }
      final days = [
        for (var i = 0; i < 7; i++)
          DateTime(widget.start.year, widget.start.month, widget.start.day + i),
      ];
      final allDay = [
        for (var day = 0; day < 7; day++)
          widget.tasks.where((task) {
            return task.due?.isTimed == false &&
                weekDayIndex(task, widget.start) == day;
          }).toList(),
      ];
      final blocks = layoutWeekEvents(
        widget.tasks,
        widget.start,
        events: widget.events,
      );
      final maxAllDay = allDay.fold<int>(
        0,
        (previous, value) => math.max(previous, value.length),
      );
      const allDayFontSize = 11.0;
      const allDayLineHeight = 1.5;
      final allDayLabelHeight =
          (MediaQuery.textScalerOf(context).scale(allDayFontSize) *
                  allDayLineHeight)
              .ceilToDouble();
      final visibleAllDayRows = math.min(maxAllDay, 2);
      final allDayHeight = math.max(
        36.0,
        6 +
            visibleAllDayRows * (allDayLabelHeight + 7) +
            (maxAllDay > 2 ? 48 : 0),
      );
      final todayIndex = daysBetween(widget.start, widget.now);
      final timeY =
          (widget.now.hour * 60 + widget.now.minute) / 60 * _hourHeight;

      return SingleChildScrollView(
        controller: _horizontal,
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          height: constraints.maxHeight,
          child: Column(
            children: [
              SizedBox(
                height: 64,
                child: Row(
                  children: [
                    if (!rtl) const SizedBox(width: _gutter),
                    for (final day in days)
                      SizedBox(
                        width: dayWidth,
                        child: _dayHeader(day, dayWidth),
                      ),
                    if (rtl) const SizedBox(width: _gutter),
                  ],
                ),
              ),
              SizedBox(
                height: allDayHeight,
                child: Row(
                  children: [
                    if (!rtl)
                      SizedBox(
                        width: _gutter,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'تمام‌روز',
                              maxLines: 1,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                    for (var day = 0; day < 7; day++)
                      SizedBox(
                        width: dayWidth,
                        child: Container(
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: scheme.shadow.withValues(alpha: 0.035),
                                blurRadius: 8,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(3),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final task in allDay[day].take(2))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: PressDepth(
                                    child: Material(
                                      color: scheme.secondaryContainer,
                                      borderRadius: BorderRadius.circular(5),
                                      child: InkWell(
                                        key: ValueKey(
                                          'week-all-day-${task.id}',
                                        ),
                                        onTap: () => widget.onOpenTask(task),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 2,
                                          ),
                                          child: Text(
                                            task.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: allDayFontSize,
                                              height: allDayLineHeight,
                                              color:
                                                  scheme.onSecondaryContainer,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (allDay[day].length > 2)
                                SizedBox(
                                  height: 48,
                                  child: TextButton(
                                    key: ValueKey(
                                      'week-all-day-more-${dateKey(days[day])}',
                                    ),
                                    onPressed: () {
                                      widget.onSelectDay(days[day]);
                                      showModalBottomSheet<void>(
                                        context: context,
                                        showDragHandle: true,
                                        builder: (sheetContext) => SafeArea(
                                          child: ListView(
                                            shrinkWrap: true,
                                            children: [
                                              for (final task in allDay[day])
                                                ListTile(
                                                  title: Text(task.title),
                                                  onTap: () {
                                                    Navigator.pop(sheetContext);
                                                    widget.onOpenTask(task);
                                                  },
                                                ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        '+${persianDigits('${allDay[day].length - 2}')} کار دیگر',
                                        maxLines: 1,
                                        softWrap: false,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (rtl)
                      SizedBox(
                        width: _gutter,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'تمام‌روز',
                              maxLines: 1,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _vertical,
                  child: SizedBox(
                    height: 24 * _hourHeight + 80,
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        for (var day = 0; day < 7; day++)
                          Positioned(
                            top: 0,
                            bottom: 80,
                            right: rtl ? day * dayWidth + 3 : null,
                            left: rtl ? null : _gutter + day * dayWidth + 3,
                            width: dayWidth - 6,
                            child: const SoftWell(
                              radius: 15,
                              padding: EdgeInsets.zero,
                              child: SizedBox.expand(),
                            ),
                          ),
                        // One shared hour gutter keeps each lane aligned.
                        for (var hour = 0; hour < 24; hour++)
                          Positioned(
                            top: hour * _hourHeight + 4,
                            left: 2,
                            width: _gutter - 8,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                persianDigits(
                                  '${hour.toString().padLeft(2, '0')}:00',
                                ),
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                          ),
                        for (final placement in blocks)
                          _event(placement, dayWidth, scheme),
                        if (todayIndex >= 0 && todayIndex < 7)
                          Positioned(
                            top: timeY,
                            right: rtl ? todayIndex * dayWidth : null,
                            left: rtl ? null : _gutter + todayIndex * dayWidth,
                            width: dayWidth,
                            child: IgnorePointer(
                              child: Center(
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: scheme.onSurfaceVariant,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: scheme.shadow.withValues(
                                          alpha: 0.12,
                                        ),
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _dayHeader(DateTime day, double width) {
    final settings = CalendarScope.of(context);
    final theme = Theme.of(context);
    final selected = daysBetween(widget.selected, day) == 0;
    final content = SizedBox(
      width: math.max(0.0, width - 6),
      height: 56,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                width < 70
                    ? weekdayInitials[day.weekday - 1]
                    : weekdayNames[day.weekday - 1],
                style: theme.textTheme.labelSmall,
              ),
              Text(
                persianDigits(
                  settings.isJalali
                      ? formatDate(day, settings).split(' ').first
                      : '${day.day}',
                ),
                style: theme.textTheme.titleMedium,
              ),
            ],
          ),
        ),
      ),
    );
    return Center(
      child: Semantics(
        label: formatDate(day, settings, withWeekday: true),
        selected: selected,
        button: true,
        child: PressDepth(
          child: InkWell(
            key: ValueKey('week-day-${dateKey(day)}'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => widget.onSelectDay(day),
            child: selected
                ? SoftWell(radius: 12, padding: EdgeInsets.zero, child: content)
                : content,
          ),
        ),
      ),
    );
  }

  Widget _event(WeekEventPlacement block, double dayWidth, ColorScheme scheme) {
    const gap = 3.0;
    final laneWidth = (dayWidth - gap * 2) / block.columns;
    final top = block.startMinute / 60 * _hourHeight;
    final height = math.min(
      24 * _hourHeight - top,
      math.max(
        24.0,
        (block.endMinute - block.startMinute) / 60 * _hourHeight - 2,
      ),
    );
    // Each overnight segment belongs to its own calendar day. The original
    // task due time is still available in the task details sheet.
    String clock(int minute) => persianDigits(
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}',
    );
    final startTime = clock(block.startMinute);
    final displayTime =
        block.event == null && block.task?.durationMinutes == null
        ? startTime
        : '$startTime–${clock(block.endMinute)}';
    final color = block.task?.isCompleted == true
        ? scheme.surfaceContainerHighest
        : block.task?.priority == TaskPriority.p1
        ? scheme.errorContainer
        : scheme.primaryContainer;
    final textColor = block.task?.priority == TaskPriority.p1
        ? scheme.onErrorContainer
        : scheme.onPrimaryContainer;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final offset = block.dayIndex * dayWidth + block.column * laneWidth + gap;
    return Positioned(
      top: top,
      right: rtl ? offset : null,
      left: rtl ? null : _gutter + offset,
      width: laneWidth - gap,
      height: height,
      child: Semantics(
        label:
            '${block.event != null ? 'رویداد ' : ''}${block.title}، $displayTime',
        button: true,
        child: PressDepth(
          child: Material(
            color: color,
            elevation: 1.3,
            shadowColor: scheme.shadow.withValues(alpha: 0.19),
            borderRadius: BorderRadius.circular(9),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey(
                'week-${block.event == null ? 'timed' : 'event'}-${block.id}-${block.dayIndex}',
              ),
              onTap: () => block.event != null
                  ? widget.onOpenEvent?.call(block.event!)
                  : widget.onOpenTask(block.task!),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        block.title,
                        maxLines: height > 55 ? 3 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                        ),
                      ),
                    ),
                    if (height > MediaQuery.textScalerOf(context).scale(42))
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          laneWidth < 100
                              ? clock(block.startMinute)
                              : displayTime,
                          maxLines: 1,
                          style: TextStyle(color: textColor, fontSize: 10),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
