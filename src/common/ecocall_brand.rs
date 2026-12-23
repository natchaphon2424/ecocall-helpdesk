//! Ecocall Helpdesk branding and locked settings.
//!
//! One of the two Rust files the Ecocall fork adds (the other, `ecocall_video.rs`, uploads
//! recordings). It runs at the start of `load_custom_client()` and fills the same tables
//! that an official signed `custom.txt` would, so upstream code paths stay untouched.
//! Source of the fork: https://github.com/natchaphon2424/ecocall-helpdesk (AGPL-3.0, based on RustDesk).

use super::*;

/// Internal name: drives the service name, config folder, install folder and
/// uninstall entry. NEVER change it after the first release, or installed
/// machines get a new ID and lose their settings.
pub const APP_NAME: &str = "EcocallHelpdesk";
/// Name shown to people in translated UI text (APP_NAME cannot contain spaces).
pub const DISPLAY_NAME: &str = "Ecocall Helpdesk Remote";

/// The signed-in technician's work is not recorded. An Ecocall admin sets this per
/// technician account on our server; the Flutter side stores the answer in this local option
/// before each connection.
pub fn no_record() -> bool {
    config::LocalConfig::get_option("ecocall-no-record") == "Y"
}

/// The program window is the customer's on/off switch: while it is closed the machine does
/// not sign in to our ID server (technicians see it offline), sends no heartbeat, and any
/// open session ends. Upstream's "stop service" path does the work (see
/// `RendezvousMediator::start_all`); only the trigger is the window instead of a menu, so
/// people never meet a separate "service".
static WINDOW_OPEN: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(true);

pub fn window_open() -> bool {
    WINDOW_OPEN.load(std::sync::atomic::Ordering::SeqCst)
}

/// Run once by the installed service's server process: looks for the window every 2 s.
/// Only a window in the server's own Windows session counts: with two people signed in
/// (fast user switching, a shared server) a window opened by one must not make the other's
/// screen reachable.
pub fn watch_window() {
    use std::sync::atomic::Ordering::SeqCst;
    #[cfg(windows)]
    if crate::platform::is_installed() && crate::is_server() {
        let check = window_in_my_session;
        WINDOW_OPEN.store(check(), SeqCst);
        std::thread::spawn(move || loop {
            std::thread::sleep(std::time::Duration::from_secs(2));
            let open = check();
            if open != WINDOW_OPEN.swap(open, SeqCst) {
                log::info!("Ecocall: program window {}", if open { "opened" } else { "closed" });
                crate::RendezvousMediator::restart();
            }
        });
    }
}

/// Is the program window (our exe without a `--` argument) open in this process's session?
#[cfg(windows)]
fn window_in_my_session() -> bool {
    use hbb_common::sysinfo::System;
    let mut sys = System::new();
    sys.refresh_processes();
    let me = std::env::current_exe()
        .map(|p| p.to_string_lossy().to_lowercase())
        .unwrap_or_default();
    let my_pid = std::process::id();
    let my_sid = crate::platform::get_current_process_session_id();
    sys.processes().values().any(|p| {
        let Ok(pid) = p.pid().to_string().parse::<u32>() else {
            return false;
        };
        pid != my_pid
            && p.exe().to_string_lossy().to_lowercase() == me
            && !p.cmd().get(1).map_or(false, |a| a.starts_with("--"))
            && crate::platform::windows::get_session_id_of_process(pid) == my_sid
    })
}

/// No choice of Windows session: the technician always sees the session of the person who
/// clicked Allow (the one this program runs in). RustDesk otherwise lists every session and
/// preselects the physical console, even at the Windows sign-in screen: picking it moved the
/// program off the customer's own (e.g. RDP) session, the customer could no longer be reached,
/// and it would let a technician see another signed-in user who never agreed. With one session
/// listed RustDesk shows no choice.
pub fn user_sessions(
    sessions: Vec<WindowsSession>,
    current_sid: Option<u32>,
) -> Vec<WindowsSession> {
    sessions
        .into_iter()
        .filter(|s| Some(s.sid) == current_sid)
        .collect()
}

pub(super) fn apply() {
    *config::APP_NAME.write().unwrap() = APP_NAME.to_owned();

    // Locked: users cannot change these in the UI.
    let overrides = json!({
        "custom-rendezvous-server": "remote.ecocall.net",
        "relay-server": "remote.ecocall.net",
        "api-server": "https://helpdesk.ecocall.net",
        "key": "ANmNV5No4OFDLzr3b2XmYKClI6GB3zVHx7BUoA6b2VM=",
        // Never let the stock RustDesk updater replace this build.
        "allow-auto-update": "N",
        "enable-check-update": "N",
        // Every outgoing (technician) session is recorded as evidence of the work done.
        "allow-auto-record-outgoing": "Y",
        "hide-server-settings": "Y",
        "hide-websocket-settings": "Y",
        "hide-powered-by-me": "Y",
        // Customers' webcams are never shown to technicians (privacy / PDPA).
        "enable-camera": "N",
        // and technicians get no "view camera" entries (RustDesk 1.5.5 builtin options)
        "hide-view-camera-menu": "Y",
        "hide-toolbar-view-camera": "Y",
        // Nobody switches recording on or off in the program: an Ecocall admin decides per
        // technician on the server (see no_record). Only the privacy notice mentions it.
        "enable-record-session": "Y",
        "hide-recording-button": "Y",
        // Recordings must play in the console's browser: H.264 (mp4), or VP9 (webm) on machines
        // without an H.264 encoder. RustDesk's first choice, H.265, does not play in many browsers.
        "codec-preference": "h264",
        // Open program = reachable, closed program = not (see `window_open`): no tray icon,
        // no "stop service" item, and connections only while the window is open.
        "hide-tray": "Y",
        "hide-stop-service": "Y",
        "allow-only-conn-window-open": "Y",
        // Upstream features that do not fit "the customer sees what the technician does and
        // stops it at any time". Enforced by the customer's program, so a stock RustDesk client
        // cannot turn them on either:
        // black screen / locked mouse and keyboard on the customer's side
        "enable-privacy-mode": "N",
        "enable-block-input": "N",
        // terminal and TCP tunnel sessions: not recorded, the tunnel reaches the customer's LAN
        "enable-terminal": "N",
        "enable-tunnel": "N",
        // the technician restarting the customer's PC (unsaved work lost, comes back offline)
        "enable-remote-restart": "N",
        // "full access" would override every lock above, camera included
        "access-mode": "custom",
        "allow-remote-config-modification": "N",
        // only through our ID server, never by IP or LAN discovery (which also answers while closed)
        "direct-server": "N",
        "enable-lan-discovery": "N",
        // installed copies need no elevation button; its text is not translated
        "hide-elevate-button-in-accept-window": "Y",
        // technician side: no saved customer Windows passwords, no switching sides, no screenshots
        // kept on the laptop, no terminal / tunnel entries
        "hide-toolbar-os-password": "Y",
        "hide-toolbar-switch-sides": "Y",
        "hide-toolbar-screenshot": "Y",
        "hide-terminal-menu": "Y",
        "hide-toolbar-terminal": "Y",
        "hide-tcp-tunneling-menu": "Y",
        "hide-toolbar-tcp-tunneling": "Y",
    });
    // Defaults: users may still change these.
    let defaults = json!({
        // Customers accept by clicking; no one-time password to read out over the phone.
        // Installed machines under contract can be switched to a permanent password.
        "approve-mode": "click",
        // Thai UI by default (customers' Windows is often English); the translation is complete.
        "lang": "th",
    });

    let to_map = |list: &'static [&'static str]| -> HashMap<String, &'static &'static str> {
        list.iter().map(|s| (s.replace('_', "-"), s)).collect()
    };
    let display = to_map(keys::KEYS_DISPLAY_SETTINGS);
    let local = to_map(keys::KEYS_LOCAL_SETTINGS);
    let settings = to_map(keys::KEYS_SETTINGS);
    let builtin = to_map(keys::KEYS_BUILDIN_SETTINGS);
    read_custom_client_advanced_settings(defaults, &display, &local, &settings, &builtin, false);
    read_custom_client_advanced_settings(overrides, &display, &local, &settings, &builtin, true);
}
