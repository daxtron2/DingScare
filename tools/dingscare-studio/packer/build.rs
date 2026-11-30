//! Embeds the studio icon into the launcher, so the packed executable carries it too.
use std::path::PathBuf;
use std::process::Command;

fn find_rc() -> Option<PathBuf> {
    if let Some(value) = std::env::var_os("RC") {
        let path = PathBuf::from(value);
        if path.is_file() {
            return Some(path);
        }
    }
    let mut kits: Vec<PathBuf> = std::fs::read_dir("C:/Program Files (x86)/Windows Kits/10/bin")
        .ok()?
        .flatten()
        .map(|entry| entry.path().join("x64/rc.exe"))
        .filter(|path| path.is_file())
        .collect();
    kits.sort();
    kits.pop()
}

fn main() {
    println!("cargo:rerun-if-env-changed=RC");
    let icon = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR"))
        .join("../assets/DingScareStudio.ico");
    println!("cargo:rerun-if-changed={}", icon.display());
    if !icon.is_file() {
        println!(
            "cargo:warning={} is missing; the launcher gets no icon (run tools/build-studio.ps1)",
            icon.display()
        );
        return;
    }
    let Some(rc) = find_rc() else {
        println!("cargo:warning=rc.exe not found; the launcher gets no icon");
        return;
    };
    let out = PathBuf::from(std::env::var("OUT_DIR").expect("OUT_DIR"));
    let script = out.join("icon.rc");
    let resource = out.join("icon.res");
    // rc treats backslashes as escapes, so the path doubles them.
    let quoted = icon.display().to_string().replace('\\', "\\\\");
    std::fs::write(&script, format!("IDI_ICON1 ICON \"{quoted}\"\n")).expect("write icon.rc");
    let status = Command::new(rc)
        .arg("/nologo")
        .arg(format!("/fo{}", resource.display()))
        .arg(&script)
        .status()
        .expect("run rc.exe");
    assert!(status.success(), "rc.exe failed on {}", script.display());
    println!("cargo:rustc-link-arg={}", resource.display());
}
