//! Ecocall Helpdesk: technicians' screen recordings go to our server, not their laptops.
//!
//! Every outgoing session is recorded (see `ecocall_brand`) into Videos\EcocallHelpdesk.
//! When a recording file is finished, it is sent to https://helpdesk.ecocall.net/ecocall/video
//! with the technician's account token. The server checks the SHA-256 of what arrived, and only
//! then is the copy on the laptop deleted, so customers' screens are not left on technicians'
//! machines and a recording cannot quietly go missing. A file that could not be sent (offline,
//! program closed right after or during the session) waits on the laptop and is sent when the
//! program next opens, after the next recording, or on the retry every 5 minutes.
//! The server answers 410 Gone when it no longer takes recordings (the way to switch this off
//! without a new build): the laptop's copy is then deleted, as after a normal upload.
//! Upstream's `hbbs_http::record_upload` (RustDesk Pro) is not used: it sends no account token
//! and treats any reply, even an error page, as success.

use hbb_common::{
    bail,
    config::{Config, LocalConfig},
    lazy_static, log, ResultType,
};
use reqwest::blocking::Client;
use scrap::record::RecordState;
use sha2::{Digest, Sha256};
use std::{
    io::Read,
    path::PathBuf,
    sync::{mpsc, Mutex},
    time::Duration,
};

const CHUNK: u64 = 8 << 20; // per request, well under Cloudflare's 100 MB limit
const RETRY: Duration = Duration::from_secs(300);

lazy_static::lazy_static! {
    static ref QUEUE: Mutex<Option<mpsc::Sender<PathBuf>>> = Default::default();
}

/// Run when the program window opens: technicians often close the program right after a
/// session, before its recording is sent, so what earlier runs left behind goes now.
pub fn start() {
    // only technicians sign in; on customers' machines this would create an empty video folder
    if !LocalConfig::get_option("access_token").is_empty() && !recordings().is_empty() {
        queue();
    }
}

/// The channel a new outgoing `Recorder` reports to: each finished file is queued for upload.
pub fn record_tx() -> Option<mpsc::Sender<RecordState>> {
    let queue = queue();
    let (tx, rx) = mpsc::channel();
    std::thread::spawn(move || {
        let mut file = None;
        // ends when the recorder is dropped; a resolution change finishes one file
        // (WriteTail) before it starts the next (NewFile)
        for state in rx {
            match state {
                RecordState::NewFile(path) => file = Some(PathBuf::from(path)),
                RecordState::WriteTail => {
                    if let Some(path) = file.take() {
                        queue.send(path).ok();
                    }
                }
                RecordState::RemoveFile => file = None, // too short, upstream deleted it
                RecordState::NewFrame => {}
            }
        }
    });
    Some(tx)
}

/// The upload worker, started by `start` or the first recording of this process, beginning with
/// the files earlier runs left behind (listed now, before this run's recording creates its own).
fn queue() -> mpsc::Sender<PathBuf> {
    let mut queue = QUEUE.lock().unwrap();
    if queue.is_none() {
        let mut waiting = recordings();
        let (tx, rx) = mpsc::channel::<PathBuf>();
        std::thread::spawn(move || loop {
            waiting.retain(|path| path.exists() && !upload(path));
            match rx.recv_timeout(RETRY) {
                Ok(path) => {
                    // let the recorder close the file
                    std::thread::sleep(Duration::from_secs(2));
                    waiting.push(path);
                }
                Err(mpsc::RecvTimeoutError::Timeout) => {} // try what is waiting again
                Err(mpsc::RecvTimeoutError::Disconnected) => break,
            }
        });
        *queue = Some(tx);
    }
    queue.clone().unwrap()
}

fn recordings() -> Vec<PathBuf> {
    let dir = crate::ui_interface::video_save_directory(false);
    let Ok(list) = std::fs::read_dir(&dir) else {
        return vec![];
    };
    let mut files: Vec<PathBuf> = list
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| {
            let name = p.file_name().and_then(|n| n.to_str()).unwrap_or_default();
            p.is_file()
                && name.starts_with("outgoing_")
                && (name.ends_with(".mp4") || name.ends_with(".webm"))
        })
        .collect();
    files.sort();
    files
}

/// true when the server has an exact copy (or wants none) and the laptop's copy is gone.
fn upload(path: &PathBuf) -> bool {
    match send(path) {
        Ok(()) => {
            log::info!("Ecocall: recording {:?} uploaded", path.file_name());
            if let Err(e) = std::fs::remove_file(path) {
                log::warn!("Ecocall: uploaded recording not deleted: {e}");
            }
            true
        }
        Err(e) => {
            log::warn!("Ecocall: recording {:?} not uploaded yet: {e}", path.file_name());
            false
        }
    }
}

fn send(path: &PathBuf) -> ResultType<()> {
    let token = LocalConfig::get_option("access_token");
    if token.is_empty() {
        bail!("technician not signed in");
    }
    let name = path.file_name().and_then(|n| n.to_str()).unwrap_or_default().to_owned();
    let api = crate::get_api_server(
        Config::get_option("api-server"),
        Config::get_option("custom-rendezvous-server"),
    );
    let url = format!("{api}/ecocall/video");
    let client = crate::hbbs_http::create_http_client_with_url(&url);
    let tech = Config::get_id(); // this laptop's ID: matches the recording to its connection
    let mut file = std::fs::File::open(path)?;
    if file.metadata()?.len() == 0 {
        return Ok(()); // nothing was recorded: just remove it
    }
    let mut hash = Sha256::new();
    let mut offset = 0u64;
    loop {
        let mut part = Vec::new();
        (&mut file).take(CHUNK).read_to_end(&mut part)?;
        if part.is_empty() {
            break;
        }
        hash.update(&part);
        let n = part.len() as u64;
        let at = offset.to_string();
        let query = [("file", name.as_str()), ("tech", tech.as_str()), ("offset", at.as_str())];
        if post(&client, &url, &token, &query, part)? {
            return Ok(());
        }
        offset += n;
        if n < CHUNK {
            break;
        }
    }
    let sha = hex::encode(hash.finalize());
    let size = offset.to_string();
    let query = [("file", name.as_str()), ("done", size.as_str()), ("sha256", sha.as_str())];
    post(&client, &url, &token, &query, vec![]).map(|_| ())
}

/// Ok(true) when the server answered 410 Gone: stop, it wants no recordings.
fn post(
    client: &Client,
    url: &str,
    token: &str,
    query: &[(&str, &str)],
    body: Vec<u8>,
) -> ResultType<bool> {
    let resp = client
        .post(url)
        .query(query)
        .bearer_auth(token)
        .body(body)
        .timeout(Duration::from_secs(120))
        .send()?;
    if resp.status() == reqwest::StatusCode::GONE {
        log::info!("Ecocall: server takes no recordings, deleting {query:?}");
        return Ok(true);
    }
    if !resp.status().is_success() {
        bail!("{} {}", resp.status(), resp.text().unwrap_or_default());
    }
    Ok(false)
}
