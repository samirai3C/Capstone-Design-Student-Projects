import '../../core/utils/formatters.dart';
import 'item.dart';

enum BorrowingStatus {
  pending('Pending'),
  approved('Approved'),
  borrowed('Borrowed'),
  returned('Returned'),
  completed('Completed'),
  declined('Declined'),
  cancelled('Cancelled');

  const BorrowingStatus(this.label);
  final String label;

  bool get isClosed =>
      this == completed || this == declined || this == cancelled;
}

/// Everything a participant can confirm. Each maps to a database function.
enum BorrowingAction {
  accept,
  decline,
  cancel,
  confirmHandover,
  confirmPayment,
  confirmDeposit,
  confirmReturn,
  confirmDepositReturn,
}

/// One row of the "who confirmed what" checklist.
class ConfirmationStep {
  const ConfirmationStep({
    required this.title,
    required this.borrowerLabel,
    required this.lenderLabel,
    this.borrowerAt,
    this.lenderAt,
  });

  final String title;
  final String borrowerLabel;
  final String lenderLabel;
  final DateTime? borrowerAt;
  final DateTime? lenderAt;

  bool get done => borrowerAt != null && lenderAt != null;
}

class BorrowingItem {
  const BorrowingItem({
    required this.id,
    required this.title,
    required this.categorySlug,
    this.coverPath,
  });

  final String id;
  final String title;
  final String categorySlug;
  final String? coverPath;

  factory BorrowingItem.fromJson(Map<String, dynamic> json) {
    final images = [...(json['item_images'] as List? ?? const [])]
      ..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
    return BorrowingItem(
      id: json['id'] as String,
      title: json['title'] as String,
      categorySlug:
          (json['item_categories'] as Map<String, dynamic>?)?['slug']
              as String? ??
          'other',
      coverPath: images.isEmpty ? null : images.first['storage_path'] as String,
    );
  }
}

class Borrowing {
  const Borrowing({
    required this.id,
    required this.item,
    required this.borrower,
    required this.lender,
    required this.startDate,
    required this.endDate,
    required this.days,
    required this.pricePerDay,
    required this.depositAmount,
    required this.feeTotal,
    required this.paymentMethodDb,
    required this.status,
    required this.createdAt,
    this.message,
    this.approvedAt,
    this.declinedAt,
    this.cancelledAt,
    this.completedAt,
    this.lenderHandoverAt,
    this.borrowerHandoverAt,
    this.borrowerPaidAt,
    this.lenderPaymentReceivedAt,
    this.borrowerDepositPaidAt,
    this.lenderDepositReceivedAt,
    this.borrowerReturnAt,
    this.lenderReturnAt,
    this.lenderDepositReturnedAt,
    this.borrowerDepositReceivedAt,
  });

  final String id;
  final BorrowingItem item;
  final OwnerSummary borrower;
  final OwnerSummary lender;
  final DateTime startDate;
  final DateTime endDate;
  final int days;
  final int pricePerDay;
  final int depositAmount;
  final int feeTotal;
  final String paymentMethodDb;
  final BorrowingStatus status;
  final DateTime createdAt;
  final String? message;
  final DateTime? approvedAt;
  final DateTime? declinedAt;
  final DateTime? cancelledAt;
  final DateTime? completedAt;
  final DateTime? lenderHandoverAt;
  final DateTime? borrowerHandoverAt;
  final DateTime? borrowerPaidAt;
  final DateTime? lenderPaymentReceivedAt;
  final DateTime? borrowerDepositPaidAt;
  final DateTime? lenderDepositReceivedAt;
  final DateTime? borrowerReturnAt;
  final DateTime? lenderReturnAt;
  final DateTime? lenderDepositReturnedAt;
  final DateTime? borrowerDepositReceivedAt;

  int get totalDue => feeTotal + depositAmount;
  bool get isFree => feeTotal == 0;
  bool get hasDeposit => depositAmount > 0;

  bool isLender(String userId) => lender.id == userId;
  OwnerSummary otherParty(String userId) =>
      isLender(userId) ? borrower : lender;

  bool isOverdue(DateTime today) =>
      status == BorrowingStatus.borrowed && today.isAfter(endDate);

  /// The confirmation checklist relevant to this borrowing.
  List<ConfirmationStep> get steps => [
    if (!isFree)
      ConfirmationStep(
        title: 'Borrowing fee ${formatWon(feeTotal)}',
        borrowerLabel: 'Borrower paid',
        lenderLabel: 'Lender received',
        borrowerAt: borrowerPaidAt,
        lenderAt: lenderPaymentReceivedAt,
      ),
    if (hasDeposit)
      ConfirmationStep(
        title: 'Deposit ${formatWon(depositAmount)} at pickup',
        borrowerLabel: 'Borrower paid',
        lenderLabel: 'Lender received',
        borrowerAt: borrowerDepositPaidAt,
        lenderAt: lenderDepositReceivedAt,
      ),
    ConfirmationStep(
      title: 'Item handover',
      borrowerLabel: 'Borrower received',
      lenderLabel: 'Lender gave',
      borrowerAt: borrowerHandoverAt,
      lenderAt: lenderHandoverAt,
    ),
    ConfirmationStep(
      title: 'Item return',
      borrowerLabel: 'Borrower returned',
      lenderLabel: 'Lender received',
      borrowerAt: borrowerReturnAt,
      lenderAt: lenderReturnAt,
    ),
    if (hasDeposit)
      ConfirmationStep(
        title: 'Deposit returned',
        borrowerLabel: 'Borrower received',
        lenderLabel: 'Lender returned',
        borrowerAt: borrowerDepositReceivedAt,
        lenderAt: lenderDepositReturnedAt,
      ),
  ];

  /// What [userId] can do right now, in display order (primary first).
  List<BorrowingAction> actionsFor(String userId) {
    final lender = isLender(userId);
    final a = <BorrowingAction>[];
    switch (status) {
      case BorrowingStatus.pending:
        if (lender) {
          a.addAll([BorrowingAction.accept, BorrowingAction.decline]);
        } else {
          a.add(BorrowingAction.cancel);
        }
      case BorrowingStatus.approved:
      case BorrowingStatus.borrowed:
        final myHandover = lender ? lenderHandoverAt : borrowerHandoverAt;
        final myPayment = lender ? lenderPaymentReceivedAt : borrowerPaidAt;
        final myDeposit = lender
            ? lenderDepositReceivedAt
            : borrowerDepositPaidAt;
        final myReturn = lender ? lenderReturnAt : borrowerReturnAt;
        if (!isFree && myPayment == null) a.add(BorrowingAction.confirmPayment);
        if (hasDeposit && myDeposit == null) {
          a.add(BorrowingAction.confirmDeposit);
        }
        if (status == BorrowingStatus.approved && myHandover == null) {
          a.add(BorrowingAction.confirmHandover);
        }
        if (status == BorrowingStatus.borrowed && myReturn == null) {
          a.add(BorrowingAction.confirmReturn);
        }
        if (status == BorrowingStatus.approved &&
            lenderHandoverAt == null &&
            borrowerHandoverAt == null) {
          a.add(BorrowingAction.cancel);
        }
      case BorrowingStatus.returned:
        final mine = lender
            ? lenderDepositReturnedAt
            : borrowerDepositReceivedAt;
        if (hasDeposit && mine == null) {
          a.add(BorrowingAction.confirmDepositReturn);
        }
      case BorrowingStatus.completed:
      case BorrowingStatus.declined:
      case BorrowingStatus.cancelled:
        break;
    }
    return a;
  }

  /// True when the user has something to do (shown as a badge on cards).
  bool needsActionFrom(String userId) => actionsFor(userId)
      .any((x) => x != BorrowingAction.cancel && x != BorrowingAction.decline);

  static const select =
      '*, item:items(id, title, item_categories(slug), item_images(storage_path, position)), '
      'borrower:profiles!borrower_id(${OwnerSummary.select}), '
      'lender:profiles!lender_id(${OwnerSummary.select})';

  static DateTime? _ts(dynamic v) =>
      v == null ? null : DateTime.parse(v as String).toLocal();

  factory Borrowing.fromJson(Map<String, dynamic> j) => Borrowing(
    id: j['id'] as String,
    item: BorrowingItem.fromJson(j['item'] as Map<String, dynamic>),
    borrower: OwnerSummary.fromJson(j['borrower'] as Map<String, dynamic>),
    lender: OwnerSummary.fromJson(j['lender'] as Map<String, dynamic>),
    startDate: parseDbDate(j['start_date'] as String),
    endDate: parseDbDate(j['end_date'] as String),
    days: j['days'] as int,
    pricePerDay: j['price_per_day'] as int,
    depositAmount: j['deposit_amount'] as int,
    feeTotal: j['fee_total'] as int,
    paymentMethodDb: j['payment_method'] as String,
    status: BorrowingStatus.values.byName(j['status'] as String),
    createdAt: _ts(j['created_at'])!,
    message: j['message'] as String?,
    approvedAt: _ts(j['approved_at']),
    declinedAt: _ts(j['declined_at']),
    cancelledAt: _ts(j['cancelled_at']),
    completedAt: _ts(j['completed_at']),
    lenderHandoverAt: _ts(j['lender_handover_at']),
    borrowerHandoverAt: _ts(j['borrower_handover_at']),
    borrowerPaidAt: _ts(j['borrower_paid_at']),
    lenderPaymentReceivedAt: _ts(j['lender_payment_received_at']),
    borrowerDepositPaidAt: _ts(j['borrower_deposit_paid_at']),
    lenderDepositReceivedAt: _ts(j['lender_deposit_received_at']),
    borrowerReturnAt: _ts(j['borrower_return_at']),
    lenderReturnAt: _ts(j['lender_return_at']),
    lenderDepositReturnedAt: _ts(j['lender_deposit_returned_at']),
    borrowerDepositReceivedAt: _ts(j['borrower_deposit_received_at']),
  );
}
