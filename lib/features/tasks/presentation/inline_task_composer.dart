import 'package:flutter/material.dart';
import 'package:menval/app/soft.dart';
import 'package:menval/core/calendar/calendar_scope.dart';
import 'package:menval/features/tasks/application/quick_capture.dart';
import 'package:menval/features/tasks/data/quick_parse.dart';
import 'package:menval/features/tasks/data/task.dart';
import 'package:menval/features/tasks/presentation/due_picker.dart';

/// One capture intent stays mounted while the list or destination changes.
class InlineTaskComposer extends StatefulWidget {
  const InlineTaskComposer({
    super.key,
    required this.session,
    required this.projectName,
    required this.onCreated,
    required this.onClose,
    this.defaultDay,
  });

  final QuickCaptureSession session;
  final String projectName;
  final DateTime? defaultDay;
  final ValueChanged<Task> onCreated;
  final VoidCallback onClose;

  @override
  State<InlineTaskComposer> createState() => InlineTaskComposerState();
}

class InlineTaskComposerState extends State<InlineTaskComposer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _ignored = <(int, int)>{};
  TaskDue? _due;
  bool _busy = false;
  String? _error;

  bool get hasDraft =>
      _busy ||
      _text.text.isNotEmpty ||
      _due != null ||
      widget.session.hasPendingRecurrence;

  bool get isBusy => _busy;

  void focus() => _focus.requestFocus();
  void unfocus() => FocusScope.of(context).unfocus();

  @override
  void didUpdateWidget(covariant InlineTaskComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      _text.clear();
      _ignored.clear();
      _due = null;
      _error = null;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    _focus.unfocus();
    final chosen = await showDuePicker(
      context,
      initial: TaskDates(due: _due),
      dueOnly: true,
    );
    if (mounted && chosen != null) setState(() => _due = chosen.due);
  }

  Future<void> _submit() async {
    if (_busy || _text.text.trim().isEmpty) return;
    final raw = _text.text.trim();
    final parsed = parseQuickTask(raw, now: DateTime.now(), ignore: _ignored);
    final due = _due;
    final capture = due == null
        ? parsed
        : QuickTask(
            title: parsed.title,
            day: due.day,
            hour: due.isTimed ? due.localTime!.hour : null,
            minute: due.isTimed ? due.localTime!.minute : 0,
            deadline: parsed.deadline,
            priority: parsed.priority,
            project: parsed.project,
            section: parsed.section,
            recurrence: parsed.recurrence,
            labels: parsed.labels,
            tokens: parsed.tokens,
          );
    final token = widget.session.token();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final task = await widget.session.capture(
        capture,
        raw,
        calendar: CalendarScope.of(context).isJalali ? 'jalali' : 'gregorian',
        defaultDay: widget.defaultDay,
      );
      if (!mounted || widget.session.token() != token) return;
      _text.clear();
      _ignored.clear();
      _due = null;
      widget.onCreated(task);
      _focus.requestFocus();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pending = widget.session.hasPendingRecurrence;
    final parsed = parseQuickTask(
      _text.text,
      now: DateTime.now(),
      ignore: _ignored,
    );
    return SoftWell(
      radius: 12,
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('inline-task-title'),
                    controller: _text,
                    focusNode: _focus,
                    enabled: !_busy && !pending,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      hintText: 'عنوان کار',
                      counterText: '',
                    ),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    onChanged: (_) => setState(() {
                      _ignored.clear();
                      _error = null;
                    }),
                  ),
                ),
                IconButton.filled(
                  key: const ValueKey('inline-task-submit'),
                  tooltip: pending ? 'ذخیرهٔ تکرار' : 'ثبت کار',
                  onPressed: _busy || _text.text.trim().isEmpty
                      ? null
                      : _submit,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                ),
                IconButton(
                  tooltip: 'بستن افزودن کار',
                  onPressed: _busy ? null : widget.onClose,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: _busy || pending ? null : _chooseDate,
                  icon: const Icon(Icons.schedule_outlined, size: 20),
                  label: Text(
                    _due == null
                        ? 'تاریخ و ساعت'
                        : describeDates(
                            TaskDates(due: _due),
                            CalendarScope.of(context),
                          ),
                  ),
                ),
                Text(
                  widget.projectName,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            if (parsed.tokens.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final token in parsed.tokens)
                    InputChip(
                      label: Text(token.text),
                      deleteButtonTooltipMessage:
                          'نادیده گرفتن «${token.text}»',
                      onDeleted: _busy || pending
                          ? null
                          : () => setState(
                              () => _ignored.add((token.start, token.end)),
                            ),
                    ),
                ],
              ),
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: TextStyle(color: colors.error)),
              ),
          ],
        ),
      ),
    );
  }
}
