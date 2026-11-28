use std::path::{Path, PathBuf};
use std::process::Command;

/// Locate qmake: QMAKE first, then a scan of the usual C:\Qt layout.
fn qmake() -> PathBuf {
    if let Some(value) = std::env::var_os("QMAKE") {
        let path = PathBuf::from(value);
        if path.is_file() {
            return path;
        }
    }
    if let Ok(versions) = std::fs::read_dir("C:/Qt") {
        let mut candidates: Vec<PathBuf> = Vec::new();
        for version in versions.flatten() {
            if !version.path().is_dir() {
                continue;
            }
            if let Ok(toolchains) = std::fs::read_dir(version.path()) {
                for toolchain in toolchains.flatten() {
                    let candidate = toolchain.path().join("bin/qmake.exe");
                    if candidate.is_file() {
                        candidates.push(candidate);
                    }
                }
            }
        }
        candidates.sort();
        if let Some(found) = candidates.pop() {
            return found;
        }
    }
    panic!("qmake.exe not found; set QMAKE to your Qt installation's qmake");
}

fn query(qmake: &Path, key: &str) -> String {
    let output = Command::new(qmake)
        .args(["-query", key])
        .output()
        .unwrap_or_else(|error| panic!("qmake -query {key}: {error}"));
    String::from_utf8_lossy(&output.stdout).trim().to_string()
}

fn main() {
    println!("cargo:rerun-if-changed=src/screenshot.cpp");
    println!("cargo:rerun-if-env-changed=QMAKE");

    let qmake = qmake();
    let headers = PathBuf::from(query(&qmake, "QT_INSTALL_HEADERS"));
    let libs = PathBuf::from(query(&qmake, "QT_INSTALL_LIBS"));
    let plugins = PathBuf::from(query(&qmake, "QT_INSTALL_PLUGINS"));

    let mut build = cc::Build::new();
    build
        .cpp(true)
        .std("c++20")
        .warnings(false)
        .file("src/screenshot.cpp");
    if std::env::var("CARGO_CFG_TARGET_ENV").as_deref() == Ok("msvc") {
        // Qt headers reject the default MSVC __cplusplus value.
        build.flag("/Zc:__cplusplus");
    }
    build.include(&headers);
    for module in ["QtCore", "QtGui", "QtQuick"] {
        build.include(headers.join(module));
    }
    build.compile("dingscare_screenshot");

    println!("cargo:rustc-link-search=native={}", libs.display());
    for library in ["Qt6Quick", "Qt6Gui", "Qt6Core"] {
        println!("cargo:rustc-link-lib={library}");
    }

    // QT_QPA_PLATFORM=offscreen needs its platform plugin next to the executable.
    // qtbridge deploys only qwindows.dll, so copy qoffscreen.dll from the Qt install.
    if let Some(profile) = PathBuf::from(std::env::var("OUT_DIR").expect("OUT_DIR"))
        .ancestors()
        .nth(3)
        .map(Path::to_path_buf)
    {
        let source = plugins.join("platforms/qoffscreen.dll");
        let target_dir = profile.join("platforms");
        let target = target_dir.join("qoffscreen.dll");
        if source.is_file() && !target.is_file() {
            std::fs::create_dir_all(&target_dir).ok();
            std::fs::copy(&source, &target).ok();
        }
    }
}
