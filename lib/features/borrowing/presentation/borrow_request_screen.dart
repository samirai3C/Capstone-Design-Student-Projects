import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../shared/models/item.dart';
import '../../listings/presentation/widgets/item_widgets.dart';
import '../../listings/providers/items_providers.dart';
import '../data/borrowings_repository.dart';
import '../providers/borrowing_providers.dart';

class BorrowRequestScreen extends ConsumerWidget {
  const BorrowRequestScreen({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(itemDetailProvider(itemId));
    return Scaffold(
      appBar: AppBar(title: const Text('Request to borrow')),
      body: item.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(itemDetailProvider(itemId)),
        ),
        data: (i) => i == null
            ? const Center(child: Text('Item not found.'))
            : _RequestForm(item: i),
      ),
    );
  }
}

class _RequestForm extends ConsumerStatefulWidget {
  const _RequestForm({required this.item});

  final Item item;

  @override
  ConsumerState<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends ConsumerState<_RequestForm> {
  final _message = TextEditingController();
  final _today = kstToday();
  late DateTime _focused = _firstSelectableDay();
  DateTime? _start;
  DateTime? _end;
  late PaymentMethod _payment = widget.item.isFree
      ? PaymentMethod.free
      : PaymentMethod.payAtHandover;
  bool _sending = false;
  String? _rangeError;

  Item get item => widget.item;

  DateTime _firstSelectableDay() {
    var d = _today.isBefore(item.availableFrom) ? item.availableFrom : _today;
    for (var i = 0; i < 366; i++) {
      if (item.isDayAvailable(d, _today)) return d;
      d = d.add(const Duration(days: 1));
    }
    return _today;
  }

  bool _isReserved(DateTime day) =>
      item.booked.any((b) => b.contains(dateOnly(day)));

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _onRangeSelected(DateTime? start, DateTime? end, DateTime focused) {
    setState(() {
      _focused = focused;
      _start = start == null ? null : dateOnly(start);
      _end = end == null ? null : dateOnly(end);
      _rangeError = _validateRange();
    });
  }

  String? _validateRange() {
    if (_start == null) return null;
    final end = _end ?? _start!;
    for (var d = _start!; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      if (!item.isDayAvailable(d, _today)) {
        return _isReserved(d)
            ? 'Your dates include ${formatShortDate(d)}, which is already reserved.'
            : 'Your dates include ${formatShortDate(d)}, when the item is not available.';
      }
    }
    final days = daysInclusive(_start!, end);
    if (days > item.maxDays) {
      return 'This item can be borrowed for at most ${item.maxDays} days.';
    }
    return null;
  }

  Future<void> _send() async {
    if (_start == null || _rangeError != null) return;
    final end = _end ?? _start!;
    setState(() => _sending = true);
    try {
      await ref
          .read(borrowingsRepositoryProvider)
          .createRequest(
            itemId: item.id,
            start: _start!,
            end: end,
            paymentMethod: _payment,
            message: _message.text.trim().isEmpty ? null : _message.text.trim(),
          );
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showSnack(context, friendlyError(e));
      }
      return;
    }
    ref.invalidate(itemDetailProvider(item.id));
    if (!mounted) return;
    setState(() => _sending = false);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.check_circle_rounded,
          color: AppColors.success,
          size: 48,
        ),
        title: const Text('Request sent!'),
        content: Text(
          '${item.owner?.fullName ?? 'The lender'} has been notified. '
          'You will get a notification when they accept or decline.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final days = _start == null ? 0 : daysInclusive(_start!, _end ?? _start!);
    final quote = FeeQuote(
      days: days,
      pricePerDay: item.pricePerDay,
      deposit: item.depositAmount,
    );
    final canSend = _start != null && _rangeError == null && !_sending;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              // Item + lender summary
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox.square(
                        dimension: 64,
                        child: ItemImage(
                          path: item.coverPath,
                          categorySlug: item.category.slug,
                          iconSize: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Lent by ${item.owner?.fullName ?? ''} · ${item.pickupArea}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          PriceLabel(pricePerDay: item.pricePerDay),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text(
                  'Choose your dates (max ${item.maxDays} ${item.maxDays == 1 ? 'day' : 'days'})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  'Tap your start date, then your return date. Tap one day twice for a single day.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ),
              TableCalendar<void>(
                firstDay: _today,
                lastDay: item.availableUntil.isBefore(_today)
                    ? _today
                    : item.availableUntil,
                focusedDay: _focused.isAfter(item.availableUntil)
                    ? item.availableUntil
                    : _focused,
                rangeStartDay: _start,
                rangeEndDay: _end,
                rangeSelectionMode: RangeSelectionMode.toggledOn,
                availableCalendarFormats: const {CalendarFormat.month: 'Month'},
                startingDayOfWeek: StartingDayOfWeek.monday,
                // Grow rows with the text size so labels are never clipped.
                daysOfWeekHeight:
                    18 * MediaQuery.textScalerOf(context).scale(1),
                rowHeight: (40 * MediaQuery.textScalerOf(context).scale(1))
                    .clamp(52.0, 90.0),
                enabledDayPredicate: (d) =>
                    item.isDayAvailable(dateOnly(d), _today),
                onRangeSelected: _onRangeSelected,
                onPageChanged: (f) => _focused = f,
                headerStyle: const HeaderStyle(
                  titleCentered: true,
                  formatButtonVisible: false,
                ),
                calendarStyle: CalendarStyle(
                  todayDecoration: BoxDecoration(
                    border: Border.all(color: AppColors.primaryInk, width: 1.5),
                    shape: BoxShape.circle,
                  ),
                  todayTextStyle: const TextStyle(color: AppColors.text),
                  rangeStartDecoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  rangeEndDecoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  rangeStartTextStyle: const TextStyle(
                    color: AppColors.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  rangeEndTextStyle: const TextStyle(
                    color: AppColors.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  rangeHighlightColor: AppColors.primary.withValues(
                    alpha: 0.18,
                  ),
                  disabledTextStyle: const TextStyle(color: Color(0xFFC9C2B6)),
                ),
                calendarBuilders: CalendarBuilders(
                  disabledBuilder: (context, day, _) =>
                      _isReserved(day) ? _ReservedDay(day: day) : null,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _Legend(color: AppColors.primary, label: 'Selected'),
                    _Legend(color: AppColors.danger, label: 'Already reserved'),
                    _Legend(color: Color(0xFFC9C2B6), label: 'Not available'),
                  ],
                ),
              ),
              if (_rangeError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(
                    _rangeError!,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),

              // Payment method (paid items only)
              if (!item.isFree) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
                  child: Text(
                    'Payment method',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final m in [
                        PaymentMethod.payAtHandover,
                        PaymentMethod.bankTransfer,
                        PaymentMethod.cash,
                      ])
                        ChoiceChip(
                          label: Text(m.label),
                          selected: _payment == m,
                          onSelected: (_) => setState(() => _payment = m),
                        ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Text(
                    'You pay the lender directly. BorrowSafe only records that payment was confirmed.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],

              const Padding(
                padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
                child: Text(
                  'Message to the lender (optional)',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  key: const Key('request-message'),
                  controller: _message,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Hello, I need this for my exam. Would Monday to Wednesday work?',
                    counterText: '',
                  ),
                ),
              ),

              // Fee breakdown
              Container(
                margin: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceGrey,
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                ),
                child: Column(
                  children: [
                    _FeeRow(
                      label: _start == null
                          ? 'Dates'
                          : '${formatDateRange(_start!, _end ?? _start!)} · $days ${days == 1 ? 'day' : 'days'}',
                      value: _start == null ? 'Not selected' : '',
                    ),
                    const SizedBox(height: 8),
                    _FeeRow(
                      label: item.isFree
                          ? 'Borrowing fee'
                          : 'Borrowing fee (${formatWon(item.pricePerDay)} × $days)',
                      value: item.isFree ? 'FREE' : formatWon(quote.fee),
                    ),
                    const SizedBox(height: 8),
                    _FeeRow(
                      label: 'Refundable deposit',
                      value: item.depositAmount == 0
                          ? 'None'
                          : formatWon(quote.deposit),
                    ),
                    const Divider(height: 24),
                    _FeeRow(
                      label: 'Total due at pickup',
                      value: formatWon(quote.total),
                      bold: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              key: const Key('send-request'),
              onPressed: canSend ? _send : null,
              child: _sending
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.navy,
                      ),
                    )
                  : Text(
                      _start == null
                          ? 'Select dates to continue'
                          : 'Send Request',
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReservedDay extends StatelessWidget {
  const _ReservedDay({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Text(
        '${day.day}',
        style: const TextStyle(
          color: AppColors.danger,
          decoration: TextDecoration.lineThrough,
          decorationColor: AppColors.danger,
        ),
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
    ],
  );
}

class _FeeRow extends StatelessWidget {
  const _FeeRow({required this.label, required this.value, this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      fontSize: bold ? 17 : 14,
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: bold
                ? style
                : const TextStyle(color: AppColors.textSecondary),
          ),
        ),
        Text(value, style: style),
      ],
    );
  }
}
