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
pub fn watch_window() {
    use std::sync::atomic::Ordering::SeqCst;
    #[cfg(windows)]
    if crate::platform::is_installed() && crate::is_server() {
        let check = || crate::check_process("", !crate::platform::is_root());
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

/// The Windows sessions a technician may pick from. RustDesk lists the physical console
/// first and preselects it, even when nobody is signed in there (only the Windows sign-in
/// screen): picking it moved the program off the customer's own session (e.g. their RDP
/// session) and the customer could no longer be reached. Only sessions with a signed-in user
/// are offered, plus the one this program runs in; with one left, no choice is shown.
/// Names come from `get_available_sessions(true)`: "Console", "Console: user", "RDP-Tcp#2: user".
pub fn user_sessions(
    sessions: Vec<WindowsSession>,
    current_sid: Option<u32>,
) -> Vec<WindowsSession> {
    sessions
        .into_iter()
        .filter(|s| s.name.contains(": ") || Some(s.sid) == current_sid)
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
