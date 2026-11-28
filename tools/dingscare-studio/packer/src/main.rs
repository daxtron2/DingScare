//! Single-file launcher: extracts the packaged Qt runtime once, then starts the studio.
#![windows_subsystem = "windows"]

use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::process::Command;
#[cfg(windows)]
use std::os::windows::process::CommandExt;
use zip::ZipArchive;

const PAYLOAD: &[u8] = include_bytes!("../../payload.zip");
const APP_EXE: &str = "dingscare_studio.exe";

fn fnv1a(bytes: &[u8]) -> u64 {
    let mut hash: u64 = 0xcbf29ce484222325;
    for byte in bytes {
        hash ^= u64::from(*byte);
        hash = hash.wrapping_mul(0x100000001b3);
    }
    hash
}

fn cache_dir(hash: u64) -> PathBuf {
    let base = std::env::var_os("LOCALAPPDATA")
        .map(PathBuf::from)
        .unwrap_or_else(std::env::temp_dir);
    base.join("DingScareStudio").join(format!("{hash:016x}"))
}

fn extract(target: &Path) -> io::Result<()> {
    let _ = fs::remove_dir_all(target);
    fs::create_dir_all(target)?;
    let mut archive = ZipArchive::new(std::io::Cursor::new(PAYLOAD))
        .map_err(|error| io::Error::new(io::ErrorKind::InvalidData, error))?;
    for index in 0..archive.len() {
        let mut entry = archive
            .by_index(index)
            .map_err(|error| io::Error::new(io::ErrorKind::InvalidData, error))?;
        let Some(relative) = entry.enclosed_name() else {
            continue;
        };
        let destination = target.join(relative);
        if entry.is_dir() {
            fs::create_dir_all(&destination)?;
            continue;
        }
        if let Some(parent) = destination.parent() {
            fs::create_dir_all(parent)?;
        }
        let mut output = fs::File::create(&destination)?;
        io::copy(&mut entry, &mut output)?;
    }
    Ok(())
}

fn install() -> io::Result<PathBuf> {
    let hash = fnv1a(PAYLOAD);
    let target = cache_dir(hash);
    let marker = target.join(".complete");
    if marker.is_file() && target.join(APP_EXE).is_file() {
        return Ok(target.join(APP_EXE));
    }
    // Extract beside the destination, then move it into place only when complete.
    let temp = target.with_file_name(format!("{:016x}.tmp-{}", hash, std::process::id()));
    let _ = fs::remove_dir_all(&temp);
    extract(&temp)?;
    fs::write(temp.join(".complete"), b"ok")?;
    let _ = fs::remove_dir_all(&target);
    if let Err(error) = fs::rename(&temp, &target) {
        let _ = fs::remove_dir_all(&temp);
        return Err(error);
    }
    Ok(target.join(APP_EXE))
}

/// The repo the launcher itself lives in, if any. The extracted app cannot see it
/// from its cache directory, so the launcher hands the path over.
fn repo_root() -> Option<PathBuf> {
    let mut dir = std::env::current_exe().ok()?.parent()?.to_path_buf();
    loop {
        if dir.join("DingScare").join("DingScare.toc").is_file() {
            return Some(dir);
        }
        if !dir.pop() {
            return None;
        }
    }
}

fn report(message: &str) {
    #[cfg(windows)]
    unsafe {
        #[link(name = "user32")]
        unsafe extern "system" {
            fn MessageBoxW(hwnd: isize, text: *const u16, caption: *const u16, kind: u32) -> i32;
        }
        let wide: Vec<u16> = message.encode_utf16().chain(std::iter::once(0)).collect();
        let caption: Vec<u16> = "DingScare Studio".encode_utf16().chain(std::iter::once(0)).collect();
        MessageBoxW(0, wide.as_ptr(), caption.as_ptr(), 0x10);
    }
    #[cfg(not(windows))]
    eprintln!("{message}");
}

fn main() {
    let exe = match install() {
        Ok(path) => path,
        Err(error) => {
            report(&format!("Could not prepare DingScare Studio:
{error}"));
            std::process::exit(1);
        }
    };
    let mut child = Command::new(exe);
    child.args(std::env::args().skip(1));
    if let Ok(cwd) = std::env::current_dir() {
        child.current_dir(cwd);
    }
    if let Some(root) = repo_root() {
        child.env("DINGSCARE_REPO", root);
    }
    #[cfg(windows)]
    child.creation_flags(0x08000000); // CREATE_NO_WINDOW: the child is a console binary.
    if let Err(error) = child.spawn() {
        report(&format!("Could not start DingScare Studio:
{error}"));
        std::process::exit(1);
    }
}
