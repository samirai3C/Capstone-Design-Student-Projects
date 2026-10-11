import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/formatters.dart';
import '../../../shared/models/borrowing.dart';

enum PaymentMethod {
  payAtHandover('pay_at_handover', 'Pay at handover'),
  bankTransfer('bank_transfer', 'Bank transfer'),
  cash('cash', 'Cash'),
  free('free', 'Free');

  const PaymentMethod(this.db, this.label);
  final String db;
  final String label;

  static PaymentMethod fromDb(String v) => values.firstWhere((m) => m.db == v);
}

/// Fee breakdown shown before sending a request. The database calculates
/// the same numbers itself; this is only for display.
class FeeQuote {
  const FeeQuote({
    required this.days,
    required this.pricePerDay,
    required this.deposit,
  });

  final int days;
  final int pricePerDay;
  final int deposit;

  int get fee => days * pricePerDay;
  int get total => fee + deposit;
}

class BorrowingsRepository {
  BorrowingsRepository(this._client);

  final SupabaseClient _client;

  /// Sends a borrow request. All checks (verified, dates free, max days …)
  /// happen in the create_borrow_request database function.
  Future<String> createRequest({
    required String itemId,
    required DateTime start,
    required DateTime end,
    required PaymentMethod paymentMethod,
    String? message,
  }) async {
    final id = await _client.rpc(
      'create_borrow_request',
      params: {
        'p_item_id': itemId,
        'p_start': toDbDate(start),
        'p_end': toDbDate(end),
        'p_message': message,
        'p_payment_method': paymentMethod.db,
      },
    );
    return id as String;
  }

  /// Borrowings where the user is the borrower (or lender), newest first.
  Future<List<Borrowing>> fetchMine(
    String userId, {
    required bool asLender,
  }) async {
    final rows = await _client
        .from('borrowings')
        .select(Borrowing.select)
        .eq(asLender ? 'lender_id' : 'borrower_id', userId)
        .order('created_at', ascending: false);
    return rows.map(Borrowing.fromJson).toList();
  }

  Future<Borrowing?> fetch(String id) async {
    final row = await _client
        .from('borrowings')
        .select(Borrowing.select)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Borrowing.fromJson(row);
  }

  /// Runs one action. Every rule (who may do what, when) is checked by the
  /// database function; errors come back as readable messages.
  Future<void> perform(String borrowingId, BorrowingAction action) {
    final id = {'p_borrowing_id': borrowingId};
    return switch (action) {
      BorrowingAction.accept => _client.rpc(
        'respond_borrow_request',
        params: {...id, 'p_accept': true},
      ),
      BorrowingAction.decline => _client.rpc(
        'respond_borrow_request',
        params: {...id, 'p_accept': false},
      ),
      BorrowingAction.cancel => _client.rpc('cancel_borrowing', params: id),
      BorrowingAction.confirmHandover => _client.rpc(
        'confirm_handover',
        params: id,
      ),
      BorrowingAction.confirmPayment => _client.rpc(
        'confirm_payment',
        params: id,
      ),
      BorrowingAction.confirmDeposit || BorrowingAction.confirmDepositReturn =>
        _client.rpc('confirm_deposit', params: id),
      BorrowingAction.confirmReturn => _client.rpc(
        'confirm_return',
        params: id,
      ),
    };
  }

  /// Calls [onChange] whenever a borrowing involving [userId] changes and
  /// returns a function that stops watching. Realtime respects RLS, so only
  /// the user's own borrowings arrive.
  void Function() watch(String userId, void Function() onChange) {
    final channel = _client.channel('borrowings-$userId');
    for (final column in ['borrower_id', 'lender_id']) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'borrowings',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: column,
          value: userId,
        ),
        callback: (_) => onChange(),
      );
    }
    channel.subscribe();
    return () => _client.removeChannel(channel);
  }
}
