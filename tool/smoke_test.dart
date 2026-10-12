// End-to-end smoke test against the LOCAL Supabase stack (`supabase start`).
// Exercises the same APIs the app uses: Auth, REST + RLS, RPC functions,
// Storage and Realtime.
//
//   tool/reset_demo.sh && dart run tool/smoke_test.dart
// (uses the optional demo accounts; never run against real data)
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:supabase/supabase.dart';

const url = 'http://127.0.0.1:54321';
final key =
    Platform.environment['SUPABASE_PUBLISHABLE_KEY'] ??
    'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH';
const password = 'BorrowSafe123!';

var _failures = 0;
void check(bool ok, String what) {
  stdout.writeln('${ok ? '  ✓' : '  ✗'} $what');
  if (!ok) _failures++;
}

// Plain-Dart clients have no secure storage for PKCE, so use the implicit flow.
SupabaseClient client() => SupabaseClient(
  url,
  key,
  authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
);

Future<SupabaseClient> login(String email) async {
  final c = client();
  await c.auth.signInWithPassword(email: email, password: password);
  return c;
}

/// Waits for the confirmation email in the local Mailpit inbox and returns its link.
Future<Uri> verificationLinkFor(String email) async {
  final http = HttpClient();
  try {
    for (var i = 0; i < 20; i++) {
      final list = await (await http.getUrl(
        Uri.parse('http://127.0.0.1:54324/api/v1/search?query=to:$email'),
      )).close();
      final data = jsonDecode(
        await list.transform(utf8.decoder).join(),
      ) as Map<String, dynamic>;
      final messages = data['messages'] as List? ?? const [];
      if (messages.isNotEmpty) {
        final id = (messages.first as Map<String, dynamic>)['ID'];
        final msg = await (await http.getUrl(
          Uri.parse('http://127.0.0.1:54324/api/v1/message/$id'),
        )).close();
        final html =
            (jsonDecode(await msg.transform(utf8.decoder).join())
                    as Map<String, dynamic>)['HTML']
                as String;
        final href = RegExp(r'href="([^"]*verify[^"]*)"')
            .firstMatch(html)!
            .group(1)!
            .replaceAll('&amp;', '&');
        return Uri.parse(href);
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    throw StateError('No verification email for $email in Mailpit');
  } finally {
    http.close();
  }
}

Future<void> main() async {
  stdout.writeln('AUTH');
  final anon = client();
  final unis = await anon.from('universities').select('name');
  check(
    unis.length == 1 && unis.first['name'] == 'Kyungsung University',
    'anonymous user can list universities',
  );
  try {
    await anon.from('items').select();
    check(false, 'anonymous user cannot read items');
  } on PostgrestException catch (e) {
    check(e.code == '42501', 'anonymous user cannot read items (${e.code})');
  }

  try {
    await anon.auth.signInWithPassword(
      email: 'minjun@borrowsafe.demo',
      password: 'wrong',
    );
    check(false, 'wrong password rejected');
  } on AuthException {
    check(true, 'wrong password rejected');
  }

  final a = await login('minjun@borrowsafe.demo');
  final b = await login('seoyeon@borrowsafe.demo');
  final admin = await login('admin@borrowsafe.demo');
  check(a.auth.currentUser != null, 'demo account logs in');

  final email = 'smoke${DateTime.now().millisecondsSinceEpoch}@ks.ac.kr';
  final signup = await anon.auth.signUp(
    email: email,
    password: password,
    emailRedirectTo: 'borrowsafe://auth-callback',
    data: {
      'full_name': 'Smoke Tester',
      'university_id': '00000000-0000-4000-a000-000000000001',
    },
  );
  check(
    signup.session == null,
    'sign-up requires email confirmation (no session yet)',
  );
  final newId = signup.user!.id;
  final newUser = client();
  try {
    await newUser.auth.signInWithPassword(email: email, password: password);
    check(false, 'login refused before email verification');
  } on AuthException catch (e) {
    check(
      e.code == 'email_not_confirmed',
      'login refused before email verification (${e.code})',
    );
  }

  // Follow the real verification email from the local Mailpit inbox.
  final link = await verificationLinkFor(email);
  check(
    link.queryParameters['redirect_to'] == 'borrowsafe://auth-callback',
    'email links back to borrowsafe://auth-callback',
  );
  final http = HttpClient();
  final verifyReq = await http.getUrl(link)
    ..followRedirects = false;
  final verifyRes = await verifyReq.close();
  await verifyRes.drain<void>();
  final location = verifyRes.headers.value('location') ?? '';
  // This plain-Dart client uses the implicit flow (tokens in the #fragment);
  // the app itself uses PKCE (?code=…). Either way it must return to the app.
  check(
    verifyRes.statusCode == 303 &&
        location.startsWith('borrowsafe://auth-callback') &&
        !location.contains('error'),
    'verification redirects back to the app (${location.split(RegExp('[?#]')).first})',
  );
  http.close();

  await newUser.auth.signInWithPassword(email: email, password: password);
  check(
    newUser.auth.currentUser?.id == newId,
    'login works after email verification',
  );
  final profile = await newUser
      .from('profiles')
      .select('full_name, verification_status, universities(name)')
      .eq('id', newId)
      .single();
  check(
    profile['full_name'] == 'Smoke Tester' &&
        profile['verification_status'] == 'unverified',
    'profile auto-created as unverified',
  );
  check(
    profile['universities']['name'] == 'Kyungsung University',
    'profile linked to university',
  );

  stdout.writeln('RLS');
  final items = await newUser.from('items').select('id');
  check(
    items.length == 9,
    'unverified student can browse own university (${items.length} items)',
  );
  try {
    await newUser
        .from('profiles')
        .update({'verification_status': 'verified'})
        .eq('id', newId);
    check(false, 'cannot self-verify');
  } on PostgrestException catch (e) {
    check(e.code == '42501', 'cannot self-verify (${e.code})');
  }
  check(
    (await newUser.from('messages').select()).isEmpty,
    'cannot read other students\' messages',
  );
  check(
    (await b.from('messages').select()).length == 3,
    'participant reads own chat',
  );
  check(
    (await b.from('student_verifications').select()).isEmpty,
    'cannot see others\' verification evidence',
  );
  final edited = await b
      .from('items')
      .update({'price_per_day': 1})
      .eq('id', '00000000-0000-4000-c000-000000000002')
      .select();
  check(edited.isEmpty, 'cannot edit someone else\'s listing');

  stdout.writeln('STORAGE');
  final png = Uint8List.fromList(List.generate(64, (i) => i));
  final path = '$newId/student-id-smoke.jpg';
  await newUser.storage
      .from('verification-docs')
      .uploadBinary(
        path,
        png,
        fileOptions: const FileOptions(contentType: 'image/jpeg'),
      );
  check(true, 'student uploads ID photo to private bucket');
  try {
    await b.storage.from('verification-docs').download(path);
    check(false, 'other student cannot download it');
  } on StorageException {
    check(true, 'other student cannot download it');
  }
  try {
    await newUser.storage
        .from('verification-docs')
        .uploadBinary(
          '${a.auth.currentUser!.id}/x.jpg',
          png,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    check(false, 'cannot upload into another user\'s folder');
  } on StorageException {
    check(true, 'cannot upload into another user\'s folder');
  }
  final itemPath = '${a.auth.currentUser!.id}/smoke/photo.jpg';
  await a.storage
      .from('item-images')
      .uploadBinary(
        itemPath,
        png,
        fileOptions: const FileOptions(contentType: 'image/jpeg'),
      );
  final removed = await a.storage.from('item-images').remove([itemPath]);
  check(
    removed.length == 1,
    'owner can delete their listing photo from storage',
  );
  final removedByOther = await b.storage.from('item-images').remove([
    '${a.auth.currentUser!.id}/x.jpg',
  ]);
  check(removedByOther.isEmpty, 'others cannot delete it');
  final signed = await admin.storage
      .from('verification-docs')
      .createSignedUrl(path, 60);
  final res = await HttpClient()
      .getUrl(Uri.parse(signed))
      .then((r) => r.close());
  check(res.statusCode == 200, 'admin opens it through a signed URL');
  await res.drain<void>();

  stdout.writeln('VERIFICATION FLOW');
  await newUser.from('student_verifications').insert({
    'user_id': newId,
    'university_id': '00000000-0000-4000-a000-000000000001',
    'student_number': '20249999',
    'document_path': path,
  });
  final pending = await newUser
      .from('profiles')
      .select('verification_status')
      .eq('id', newId)
      .single();
  check(
    pending['verification_status'] == 'pending',
    'submitting sets status to pending',
  );
  final queue = await admin
      .from('student_verifications')
      .select('id, profiles!user_id(full_name)')
      .eq('status', 'pending');
  check(
    queue.any((r) => r['profiles']['full_name'] == 'Smoke Tester'),
    'admin sees request in queue (${queue.length} pending)',
  );
  try {
    await b.rpc(
      'admin_review_verification',
      params: {'p_verification_id': queue.first['id'], 'p_approve': true},
    );
    check(false, 'non-admin cannot approve');
  } on PostgrestException catch (e) {
    check(
      e.message == 'Admin only.',
      'non-admin cannot approve ("${e.message}")',
    );
  }

  stdout.writeln('REALTIME');
  final received = Completer<Map<String, dynamic>>();
  final channel = newUser
      .channel('smoke-notifications')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: newId,
        ),
        callback: (p) =>
            received.isCompleted ? null : received.complete(p.newRecord),
      );
  final subscribed = Completer<void>();
  channel.subscribe((status, _) {
    if (status == RealtimeSubscribeStatus.subscribed &&
        !subscribed.isCompleted) {
      subscribed.complete();
    }
  });
  await subscribed.future.timeout(const Duration(seconds: 10));
  // The server needs a moment to register the database listener after joining.
  await Future<void>.delayed(const Duration(seconds: 3));

  final mine = queue.firstWhere(
    (r) => r['profiles']['full_name'] == 'Smoke Tester',
  );
  await admin.rpc(
    'admin_review_verification',
    params: {'p_verification_id': mine['id'], 'p_approve': true},
  );
  final verified = await newUser
      .from('profiles')
      .select('verification_status')
      .eq('id', newId)
      .single();
  check(
    verified['verification_status'] == 'verified',
    'admin approval verifies the student',
  );
  try {
    final note = await received.future.timeout(const Duration(seconds: 10));
    check(
      note['type'] == 'verification_approved',
      'student receives live notification: "${note['title']}"',
    );
  } on TimeoutException {
    check(false, 'student receives live notification');
  }
  await newUser.removeChannel(channel);

  stdout.writeln('FUNCTIONS');
  final convs = await a.rpc('my_conversations') as List;
  check(
    convs.length == 1 && convs.first['unread_count'] == 1,
    'my_conversations returns chat with unread count',
  );
  try {
    await b.rpc(
      'create_borrow_request',
      params: {
        'p_item_id': '00000000-0000-4000-c000-000000000002',
        'p_start': DateTime.now()
            .add(const Duration(days: 4))
            .toIso8601String()
            .substring(0, 10),
        'p_end': DateTime.now()
            .add(const Duration(days: 5))
            .toIso8601String()
            .substring(0, 10),
      },
    );
    check(false, 'reserved dates refused');
  } on PostgrestException catch (e) {
    check(
      e.message.contains('already reserved'),
      'reserved dates refused: "${e.message}"',
    );
  }

  for (final c in [anon, a, b, admin, newUser]) {
    await c.dispose();
  }
  stdout.writeln(
    _failures == 0 ? '\nSMOKE TEST PASSED' : '\nSMOKE TEST FAILED ($_failures)',
  );
  exit(_failures == 0 ? 0 : 1);
}
