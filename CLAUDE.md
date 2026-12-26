# CLAUDE.md — ژینگەپارێزی کەلار

Flutter + Supabase app for the Kalar waste department. It covers attendance, payroll, store (مەخزەن), workshop (وەرشە), vehicles and fuel.

## Talking to the user
- Always reply in **Kurdish Sorani** (Arabic script), short and practical. The user may write Sorani in Latin letters.
- The app UI is Kurdish and RTL. Keep new UI text in Sorani.
- The user runs builds on Windows. Commands for them must be **PowerShell** commands run in the project folder.

## Hard rules
- **Never push or merge until the user says so** («git bka» = push now, one time). Commit locally.
- No screenshots to the user unless asked. No zip unless asked («zip bka»).
- Never commit secrets or real data: `supabase_config.json`, `google-services.json`, `key.properties`, `*.jks`, `*.xlsx`, `*.zip`. The repo is **public**.
- No `service_role` or secret keys in app code. Never paste secrets in chat.
- Don't add or change live workers or staff in the database without explicit approval.
- No pull requests. Don't build multi-city support.
- Keep the payroll Excel title exactly «پرۆژەی کۆکردنەوەی خۆڵ و خاشاکی کەلار».
- Never `rm` an unquoted shell-variable path.
- Before replacing a live SQL function, check that the live definition matches the repo.
- Don't edit `kalar_guide_new`. It is a different app.

## Layout
- `lib/screens/` holds the UI. `admin/` is the admin panel; `admin_screen.dart` has `part` files per tab. The other folders are `store/`, `workshop/`, `reports/` (shared report kit + fuel report) and `worker/`.
- `lib/services/` holds data access (Supabase RPCs), PDF and Excel builders, and offline support (`offline_http.dart`, `outbox.dart`).
- `supabase/migrations/` contains SQL migrations named `YYYYMMDD000000_name.sql`. Apply them through the Supabase MCP. The project id is `lixztsssnibhapwokgpl`.
- Theme tokens live in `lib/theme.dart`: `AppColors`, `AppText`, `AppRadius`. Shared widgets are in `lib/screens/attendance_widgets.dart` (`attSnack`, `attConfirm`, `attPickSheet`, `showAttSheet`).

## Conventions and gotchas
- Services expose a replaceable static `loader`, or a screen has a `preview:` parameter, so tests can avoid Supabase.
- After adding a read-only RPC, run `python3 tool/gen_read_rpcs.py`. It regenerates `lib/services/read_rpcs.g.dart`, which is the offline cache list.
- **pdf package tables are always LTR.** Reverse the column lists and widths for RTL (`HubPdf.table` already does this). The Vazirmatn PDF font has no ✓ ✗ ⚠ glyphs.
- In a Scaffold `bottomNavigationBar`, never use a bare `Center`/`Align`. Use `heightFactor: 1`, otherwise the bar fills the whole screen.
- Store logic:
  - `store_moves` kinds are in, out, return and adjust.
  - An out with a `lot_id` is supervisor→worker and does not reduce stock.
  - Lots take stock at creation; lot returns give it back.
- A job that adds rows goes through `Once` (`lib/services/once.dart`) and a case in the SQL function `once()`, so a weak connection cannot record it twice.
- New tables are in the backup by themselves (`backup_index`). Leave one out only by name in `_backup_skip()`.
- On the computer, pages open beside the side list: in the admin panel push with `_push` / `_nav`, not with `Navigator.of(context)`.
- Edit Dart files with targeted edits. A formatter hook may split one-line `if` statements; fix any resulting `curly_braces` lints.

## Checks before committing
```
flutter analyze --fatal-infos
timeout 1500 flutter test      # must start with "timeout": a hook blocks bare "flutter test"
git ls-files | grep -cE "supabase_config.json$|google-services.json$|key.properties$|\.jks$|\.xlsx$|\.zip$"   # must be 0
```
Push with `git -c push.negotiate=true push origin main`, only when told.

## User's Windows commands (for reference)
```
git fetch origin; git reset --hard origin/main
.\build_release.ps1    # Android APK
.\build_windows.ps1    # Windows (if a CMake path error appears: Remove-Item -Recurse -Force build\windows)
.\deploy_web.ps1       # web build + deploy
```
