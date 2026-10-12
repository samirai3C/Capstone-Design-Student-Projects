# BorrowSafe – Capstone Demo Script (≈10 minutes)

## Before the presentation (demo mode)
```bash
open -a Docker                      # wait until Docker Desktop is running
cd ~/borrowsafe
supabase start
tool/reset_demo.sh                  # LOCAL reset + optional demo data (dates relative to today)

# Android
flutter run --dart-define-from-file=env.json --dart-define=ENABLE_DEMO_MODE=true -d emulator-5554
# optional second device to show live updates – iOS simulator
flutter run --dart-define-from-file=env.json --dart-define=ENABLE_DEMO_MODE=true -d "iPhone 17"
# or the web
flutter run --dart-define-from-file=env.json --dart-define=ENABLE_DEMO_MODE=true -d chrome
```
`ENABLE_DEMO_MODE=true` shows the **demo-account chips** on the login screen (one tap fills
the form). Without it the app shows the normal login/sign-up screen only.
Password for every demo account: `BorrowSafe123!`

## After the presentation – back to clean real-user mode
```bash
supabase db reset                   # removes all demo accounts and listings
flutter run --dart-define-from-file=env.json -d <device>    # no ENABLE_DEMO_MODE
```
Optional talking point: show that a clean reset has no users or listings, and that
`supabase/demo/demo_data.sql` refuses to load without the reset script's flag or when real
accounts exist.

| Who | Account | Role in the demo |
|---|---|---|
| Student A – Minjun Kim | minjun@borrowsafe.demo | lender (camera, projector…) |
| Student B – Seoyeon Park | seoyeon@borrowsafe.demo | borrower |
| Student C – Jihoon Lee | jihoon@borrowsafe.demo | not yet verified |
| Admin | admin@borrowsafe.demo | moderator |

Tip: use **Android = Student A (lender)** and **iPhone = Student B (borrower)** side by side –
every action appears on the other phone live.

---

## 1. The problem & concept (1 min, slides)
University students buy things they need for a few days. BorrowSafe lets verified students
of the same university lend and borrow instead – safely and with a clear record.

## 2. Verification keeps it university-only (1.5 min)
1. Log in as **Student C** → Home shows *"Verification under review"*.
2. Tap **Lend** → *"Verification under review"* sheet: unverified students cannot lend, borrow or chat.
3. Log out, log in as **Admin** → My Page → **Verification requests** → approve Jihoon.
   *(Talking point: the student-ID photo is in a private bucket; only admins can open it,
   via a 10-minute signed link.)*

## 3. Browse like Karrot (1 min) – Student B
1. Home: university header, search bar, category chips, *FREE* labels, "Available today".
2. Explore → search "camera"; toggle **Free only**; open **Filters** (condition, pickup area); sort by price.

## 4. Borrow request + overlap protection (2 min) – Student B
1. Open **Canon EOS 200D Camera** → lender card (verified, rating) → **Request to Borrow**.
2. The calendar shows the existing reservation (3–6 days from today) **struck through in red**.
3. Try a range across it → *"Your dates include …, which is already reserved."*
4. Choose 3 free days → **₩5,000 × 3 = ₩15,000 + ₩20,000 deposit = ₩35,000** → add a message → **Send Request**.
   *(Talking point: the database itself refuses overlapping approved bookings – a PostgreSQL
   exclusion constraint – even if two lenders tap Accept at the same moment. Show
   `supabase/tests/test_security_and_flow.sql` TEST 7 if asked.)*

## 5. Lender accepts – live (1.5 min) – Student A
1. Bell shows a new notification; My Page shows **"1 new"** → **My Lending → Requests**.
2. Card shows borrower (verified badge, rating), dates, fee, deposit, message → **Accept**.
3. On Student B's phone the status changes to **Approved** without refreshing.

## 6. Chat, handover, return, deposit (2 min)
1. Borrowing details → **Chat** → arrange pickup ("Library at 3 pm?") – messages appear live.
2. Both confirm the **fee**, **deposit** and **handover** → status **Borrowed**.
3. Borrower taps **Return Item**, lender **Confirm Item Returned** → **Returned**.
4. Lender **I returned the deposit**, borrower **I received my deposit back** → **Completed**.
   *(Talking point: BorrowSafe never touches money – it only records both sides' confirmations.)*

## 7. Reviews, reports, admin (1 min)
1. **Review** the other student (5 stars + comment) → rating appears on their public profile.
2. Item ⋮ → **Report listing** → as Admin: **Reports** → Hide listing / Resolve with a note →
   the reporter gets a notification.

## 8. Wrap-up (30 s)
- Runs on **Android, iOS and the web** from one Flutter codebase.
- Security in the database (Row Level Security + server functions), not only in the app.
- Tested: 49 Flutter tests, 20 database test groups, API smoke test, end-to-end tests on
  Android, iOS and Chrome (see `docs/TESTING.md`).

## If something goes wrong during the demo
| Symptom | Fix |
|---|---|
| "No connection" right after a reset | wait a few seconds, tap **Try again** |
| No demo-account chips on the login screen | start the app with `--dart-define=ENABLE_DEMO_MODE=true` |
| Demo accounts "incorrect password" / missing | run `tool/reset_demo.sh` (plain `supabase db reset` has no demo users) |
| Login says incorrect password | demo password is `BorrowSafe123!` |
| Old data / dates look wrong | `tool/reset_demo.sh` |
| Docker not running | `open -a Docker`, then `supabase start` |
