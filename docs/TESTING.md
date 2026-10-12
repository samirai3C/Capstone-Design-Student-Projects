# BorrowSafe – Testing Report

## Test suites
| Suite | Command | Count | What it covers |
|---|---|---|---|
| Flutter unit + widget tests | `flutter test` | 91 tests | rules, validation, screens, demo-mode gating, WCAG colour contrast, large-text / small-screen layout (offline fakes) |
| Database security & logic | `tool/reset_demo.sh` then `psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f supabase/tests/test_security_and_flow.sql` | 21 groups | RLS, overlap protection, full lifecycle, admin, typed status returns |
| Same SQL on plain PostgreSQL | `supabase/tests/run_db_tests.sh` | 21 groups | migrations apply cleanly from scratch |
| Database linter | `supabase db lint --local --fail-on warning` | – | plpgsql type checks; must report no issues |
| API smoke test | `tool/reset_demo.sh && dart run tool/smoke_test.dart` | 30 checks | Auth (incl. real verification email via Mailpit), REST+RLS, Storage, Realtime, functions |
| End-to-end, Android | `tool/e2e.sh emulator-5554` | 1 flow | real app + local Supabase |
| End-to-end, iOS | `tool/e2e.sh <iPhone-simulator-id>` | 1 flow | real app + local Supabase |
| End-to-end, Web (Chrome) | `tool/reset_demo.sh`, then `node tool/web_e2e/e2e.mjs` | 1 flow | release web build + local Supabase |

The end-to-end flow: log in → browse → search → item details → borrow request with calendar
dates (₩35,000 total) → live chat message → My Borrowing → log out.

All suites passed on the final build.

## Two data modes
| Mode | Command | Data |
|---|---|---|
| Clean real-user mode (default) | `supabase db reset` | migrations + bootstrap only: 1 university, 14 categories, **no users, listings, borrowings, chats, reviews or notifications** |
| Presentation / demo mode | `tool/reset_demo.sh` + app flag `--dart-define=ENABLE_DEMO_MODE=true` | bootstrap + optional demo data (4 accounts, 9 listings, 4 borrowings, 2 reviews, 1 chat) |

The suites that use demo accounts (database tests, smoke test, end-to-end tests) load the demo
data via `tool/reset_demo.sh` (`tool/e2e.sh` does this automatically). Afterwards run
`supabase db reset` to return to clean mode.

### Environment-separation checks
| Check | Result |
|---|---|
| Clean `supabase db reset` | 0 auth users, 0 profiles, 0 items, 0 borrowings, 0 reviews, 0 conversations, 0 messages, 0 notifications, 0 verifications; 1 university, 14 categories |
| Real sign-up on the clean database (public API with the publishable key) | session returned; profile auto-created as *unverified* at Kyungsung University |
| Loading `demo_data.sql` without the reset script's flag | refused: *"Refusing to load BorrowSafe demo data…"*; nothing inserted |
| Loading demo data while a real account exists (even with the flag) | refused: *"…this database contains real user accounts."*; nothing inserted |
| `tool/reset_demo.sh` (twice in a row) | demo dataset restored exactly; 0 non-demo accounts |
| App without `ENABLE_DEMO_MODE` | widget test: no demo chips, e-mails or password anywhere on the login screen |
| App with `ENABLE_DEMO_MODE=true` | widget test: chips shown and fill the login form |
| Secrets | no secret / service-role key in Flutter code, committed scripts or `env.json` (publishable key only) |

## Spec §39 – required tests
| Required test | Where it is verified |
|---|---|
| User registration | widget test *sign up…*; smoke test (sign-up → profile auto-created); device test |
| Login / Logout | widget tests (+ demo-mode gating) (*login validates*, *wrong password*, *successful login…logout*); e2e (all platforms) |
| University verification | DB TEST 2, 12; smoke test (private upload → pending → admin approve → live notification); device test |
| Create / Edit / Delete listing | widget test (*create listing errors*); device test (publish with photo, edit price, pause, delete incl. photo removal); smoke test (photo deletion permissions) |
| Browse items / Search / Category filters | widget tests (*Home feed*, *Explore searches*); e2e; device test (search, price sort, Free only, condition filter) |
| Borrow request | widget test (*borrow request: pick dates, see fee, send*); DB TEST 6, 8; e2e |
| Approve / Decline request | DB TEST 7; widget test (*lender … accepts it*); device test |
| **Overlapping booking prevention** | DB TEST 7 – two overlapping pending requests, only one can be approved; race-condition attempt refused; even the DB owner cannot create overlapping approved rows (exclusion constraint); unit test (spec example 15–18 vs 17–20); device test (reserved days disabled, crossing range refused) |
| Chat permissions | DB TEST 9, 18; smoke test (outsider cannot read chat); device test (live messages) |
| Payment confirmation | DB TEST 10; unit tests (*actionsFor*); device test |
| Deposit confirmation | DB TEST 10, 11; device test (paid at pickup, returned at end) |
| Handover confirmation | DB TEST 10; widget test (*borrower … confirm handover*); device test |
| Return confirmation | DB TEST 10, 11; device test |
| Favorites | widget test (*favorite heart*); device test |
| Reviews | DB TEST 10, 20 (once per person, never self, only after completion); widget test (*leave a review once*); device test |
| Notification creation | DB TEST 15, 19, 20; widget test (*bell … opens its target*); device test |
| Admin access protection | DB TEST 12, 13, 19; smoke test (*non-admin cannot approve*); admin screens hidden for students |

## Also tested
| Condition | Result |
|---|---|
| **Slow / dead network** | API gateway container paused while the app was open: the app shows *"No connection. Check your internet and try again."* with **Try again** (database requests time out after 8 s with at most 2 retries), and recovers automatically when the server returns. Before the fix it spun for 1–2 minutes (Riverpod and Supabase retry defaults). |
| **Empty results** | widget test (*No matching items*); empty states on every list |
| **Invalid forms** | widget tests for login, sign-up, listing, report forms; DB check constraints |
| **Unauthorized users** | DB TESTS 2–5, 9, 12–14; smoke test (anonymous cannot read items; cannot self-verify; cannot edit others' listings) |
| **Expired sessions** | JWT lifetime set to 60 s, session revoked on the server: the app's token refresh failed and it returned to the login screen cleanly. |
| **Missing images** | listings without photos show a category icon; broken image URLs fall back to the same; missing verification document shows "Document image unavailable" |
| **Booking conflicts** | see overlap prevention above |
| **Time zones** | dates use Korean time (KST) in the app and database; unit test checks 16:00 UTC is already the next day in Korea |
| **Small screens / web** | layout overflows fixed (wrapping rows, compact action bar, scrollable sheets); on wide browser windows the app is shown at phone width |

## Bugs found by testing and fixed
1. Placeholder-URL check never matched (hostnames are lower-cased) – env tests.
2. Supabase `.order()` sorts descending by default – categories reversed and *Price: low to high* sorted high to low.
3. Deleting a listing left its photo in storage – storage needed a SELECT policy (migration 007).
4. Borrowers lost access to an item if the lender paused it (migration 008).
5. Spinner kept running behind the "Request sent!" dialog.
6. Selected filter chips had navy text on a navy background.
7. Dead network: endless spinner (no request timeout + 10 automatic retries).
8. Several narrow-screen overflows (search bar, lender card, timeline, profile header, login link).
9. Notification bell was announced to screen readers only as a number.
10. Database linter (`plpgsql_check`, reported on the hosted staging project): six `RETURN`
    statements in `respond_borrow_request`, `cancel_borrowing`, `confirm_handover` and
    `_maybe_complete` returned bare text literals from functions declared
    `RETURNS public.borrowing_status`. Behaviour was correct (implicit conversion), but the
    conversion is now explicit (`'approved'::public.borrowing_status`) in the new migration
    `010_explicit_borrowing_status_casts.sql`; migration 003 is unchanged. The redefined
    functions differ from the originals only in those six lines (verified with
    `pg_get_functiondef` before/after; owner, grants, `SECURITY DEFINER` and `search_path`
    unchanged). **TEST 21** drives every affected return path (declined, approved,
    cancelled, handover approved/borrowed, returned-with-deposit-outstanding, completed via
    deposit refund, completed directly after return) and checks the value and type; the
    linter now reports no issues.

## Known limitations
- **Flutter web:** pressing the browser Back button while a chat text field has focus can log a
  harmless focus-traversal error from the Flutter framework in the browser console; the app keeps
  working normally.
- Return reminders run daily via `pg_cron` (09:00 KST) as in-app notifications; push
  notifications are planned for a later version.
- Local development uses `http://` (local Supabase); a hosted deployment must use `https://`.

## Email verification, login and password reset (deep links)
Tested against local Supabase with email confirmation on; emails read from Mailpit.

| Check | Result |
|---|---|
| Sign-up in the Android app | large **"Check your email"** dialog with the address, **Go to Login**, and *Resend* (60 s cooldown) |
| Verification email | addressed to the new user; link has `redirect_to=borrowsafe://auth-callback` |
| Login before verifying | **"Email not verified – Please verify your email before logging in."** dialog with *Resend verification email* (cooldown after sending) |
| Tapping the email link in Chrome on Android | Supabase confirms the email and redirects to `borrowsafe://auth-callback`; **BorrowSafe opens** with *"Email verified successfully. You can now log in."* (no localhost page) → Login shows the same notice → login succeeds |
| Re-using an old link | Supabase redirects with `error_code=otp_expired`; app shows *"This link has expired or was already used…"* (no crash) |
| Forgot password → email link → app | *Set a new password* → *"Password updated. Log in with your new password."* → login with the new password works |
| iOS | URL scheme registered (iOS offers *Open in "BorrowSafe"*); same handling code as Android; e2e test passes on the iPhone simulator |
| Error messages | widget/unit tests: wrong password → *"We couldn't log you in…"*, duplicate e-mail → *"An account already exists with this email."*, rate limit, expired link; unknown errors never show raw Supabase text |
| Admin & policies | no database or policy changes; demo admin login and all 21 database test groups pass |
