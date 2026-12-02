//! Ecocall Helpdesk branding and locked settings.
//!
//! This is the only Rust file the Ecocall fork adds. It runs at the start of
//! `load_custom_client()` and fills the same tables that an official signed
//! `custom.txt` would, so upstream code paths stay untouched.
//! Source of the fork: https://github.com/natchaphon2424/ecocall-helpdesk (AGPL-3.0, based on RustDesk).

use super::*;

/// Internal name: drives the service name, config folder, install folder and
/// uninstall entry. NEVER change it after the first release, or installed
/// machines get a new ID and lose their settings.
pub const APP_NAME: &str = "EcocallHelpdesk";
/// Name shown to people in translated UI text (APP_NAME cannot contain spaces).
pub const DISPLAY_NAME: &str = "Ecocall Helpdesk Remote";

/// Customers whose sessions are not recorded. Ecocall staff set this per customer on our
/// server; the Flutter side caches the answer in this local option before each connection.
pub fn no_record(id: &str) -> bool {
    config::LocalConfig::get_option("ecocall-no-record")
        .split(',')
        .any(|s| !s.is_empty() && s == id)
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
        // Customers cannot switch recording off; Ecocall decides per customer on the server
        // (see no_record). The privacy notice tells customers sessions are recorded.
        "enable-record-session": "Y",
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
