import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/formatters.dart';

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
}
