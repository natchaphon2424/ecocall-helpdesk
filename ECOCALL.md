# Ecocall Helpdesk

Remote-support client used by Ecocom Co., Ltd. technicians. It is a modified build of
[RustDesk](https://github.com/rustdesk/rustdesk) and is distributed under the same license, AGPL-3.0
(see `LICENCE`). RustDesk is © Purslane Tech Pte. Ltd. and its contributors.

Download: https://download.ecocall.net/helpdesk

## Changes from upstream RustDesk

The fork is kept as small as possible so every upstream release can be merged.

| File | Change |
|---|---|
| `src/common/ecocall_brand.rs` (new) | App name `EcocallHelpdesk`, our ID/relay/API server and key, auto-update off, technician-side session recording on, sessions in H.264 (recordings play in a browser), server settings hidden, camera access off and RustDesk's "view camera" entries hidden (its builtin options `hide-view-camera-menu`, `hide-toolbar-view-camera`), Thai UI by default, nobody switches recording in the program (no record button); `no_record()`: the signed-in technician is not recorded when an Ecocall admin says so; no tray icon and no "stop service" item; `watch_window()`: the program window is the on/off switch (below) |
| `src/common/ecocall_video.rs` (new) + `src/client.rs`, `src/core_main.rs` (1 line each) | Each finished recording is sent to our server with the technician's account token (`/ecocall/video`); the server checks its SHA-256, then the copy on the technician's laptop is deleted (also when the server answers 410: it takes no recordings). Files that could not be sent are sent when the program next opens (`src/core_main.rs`, 1 line), after the next recording, or on a retry every 5 minutes |
| `src/common.rs` | 4 lines: load the modules above and below at startup |
| `flutter/lib/desktop/widgets/ecocall_consent.dart` (new) + `server_page.dart` (12 lines) | Thai request card with the technician's name above the Accept button (recording is mentioned only in the privacy notice); buttons read อนุญาต / ไม่อนุญาต, Disconnect reads หยุดการรีโมท; green header; no permission buttons for customers |
| `libs/scrap/src/common/codec.rs` (1 line + comment), `flutter/lib/common/widgets/toolbar.dart` (1 line + comment) | Sessions use H.264 (locked in `ecocall_brand.rs`) so recordings play in the console's browser; the lock also covers customers connected before it, and the session's codec menu is hidden |
| `src/client/io_loop.rs` (1 line) | No recording for technicians our server marks as not recorded |
| `flutter/lib/consts.dart` (2 lines) | Request window 620 px tall (was 490) so the card and buttons fit |
| `flutter/lib/common.dart` `MyTheme` + `_msgboxColor` (5 lines) | Accent, button and message-box colour = Ecocall green |
| `desktop_tab_page.dart` (3 lines) | Settings menu only for logged-in technicians; the window's close button asks first while a technician is connected |
| `flutter/lib/ecocall/ecocall.dart` (new) + `common.dart`, `desktop_home_page.dart` (1–2 lines each) | Technicians must log in before connecting, then the app asks our server, with the account token, whether this technician is recorded (`/ecocall/record-policy`); if the server refuses the token (account disabled or deleted, password reset by an admin) the technician is signed out and must sign in again; privacy notice at start-up (`notice.dart`: text from our server, last one kept for offline starts, consent recorded) |
| `flutter/lib/ecocall/home.dart` (new) + `desktop_home_page.dart` (1 line) | Our home page: customers see one plain status line, their ID and a "ปิดโปรแกรม" button (closing ends a session, so it asks first while a technician is connected); technicians log in and get the connect page; About; update banner (our update channel: `app.json` "latest" on our server, offered only with a valid Ed25519 signature from our update key (`update_check.dart`) and newer than the `ecocall-build.txt` written by the workflow, MSI checked by SHA-256); screen texts from `app.json` "texts", signed the same way and checked per key for length and placeholders (`texts.dart`; no "texts" = built-in wording); if remote support is off when the program opens, it is set up again (Windows asks for admin rights). The upstream home page stays in the file, unused |
| `src/server/connection.rs` (5 lines) | Audit log posts: our API server's `{"code":0}` reply counts as stored (upstream expects an empty body and retried, storing each record 3 times) |
| `src/rendezvous_mediator.rs` (4 lines), `src/hbbs_http/sync.rs` (2 lines) | Open program = reachable, closed program = not: while the window is closed the machine is not signed in to our ID server (technicians see it offline), sends no heartbeat, and open sessions end. Upstream's "stop service" path does this; only the trigger is the window |
| `src/client.rs` (1 line + comment) | No login token on the rendezvous request (open-source hbbs has no TCP key exchange; with a token the connect timed out) |
| `src/lang.rs` (1 line), `src/lang/th.rs` (5 lines) | Translated text says "Ecocall Helpdesk"; Thai "Prompt" reads แจ้งเตือน; the technician is told the customer's program is not open (offline / window closed); Thai for the login errors rustdesk-api sends (`UserDisabled`, wrong password) |
| `Cargo.toml`, `flutter/windows/runner/Runner.rc`, `libs/portable/Cargo.toml` | Product name, company, copyright notice |
| `res/*`, `flutter/assets/icon.svg`, `flutter/windows/runner/resources/app_icon.ico` | Ecocall icons |
| `.github/workflows/ecocall-windows.yml` (new) | Windows x64 build (manual run) |
| `.github/workflows/` `flutter-nightly`, `playground`, `update-webpki-roots` (removed) | Upstream's scheduled builds, which fail on this fork |
| `flutter/test/ecocall_*_test.dart` (new) | Our screens at their longest texts, the notice dialog, update and text signatures: `flutter test test/ecocall_*` in seconds, no build needed |

Branch `ecocall` = latest upstream release tag + the changes above, as five commits:

1. **brand** – names, icons, colours, locked settings, Thai text, H.264 lock, window = on/off switch
2. **customer screens** – home page, request card, privacy notice, update banner, signed texts, tests
3. **technician sign-in** – login before connecting, recording policy, rendezvous token, audit reply
4. **recordings** – upload to our server, no recording when the server says so
5. **build** – Windows workflow, upstream scheduled workflows removed

To move to a new RustDesk release: start a branch at its tag, cherry-pick the five commits, resolve
conflicts (they can only be in the few lines added to upstream files), drop our code where upstream
now has an option for it, run `flutter test test/ecocall_*`, build once, test on real machines.
Upstream files only get the lines that call our code; the work lives in our own files.
