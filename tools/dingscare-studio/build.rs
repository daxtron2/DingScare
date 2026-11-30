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

    embed_icon();
}

/// Finds rc.exe: RC first, then the Windows SDK, then the Visual Studio toolset.
fn find_rc() -> Option<PathBuf> {
    if let Some(value) = std::env::var_os("RC") {
        let path = PathBuf::from(value);
        if path.is_file() {
            return Some(path);
        }
    }
    let mut sdk: Vec<PathBuf> = std::fs::read_dir("C:/Program Files (x86)/Windows Kits/10/bin")
        .map(|entries| {
            entries
                .flatten()
                .map(|entry| entry.path().join("x64/rc.exe"))
                .filter(|path| path.is_file())
                .collect()
        })
        .unwrap_or_default();
    sdk.sort();
    if let Some(found) = sdk.pop() {
        return Some(found);
    }
    let mut toolsets: Vec<PathBuf> = std::fs::read_dir("C:/Program Files/Microsoft Visual Studio/2022")
        .map(|entries| {
            entries
                .flatten()
                .flat_map(|edition| {
                    std::fs::read_dir(edition.path().join("VC/Tools/MSVC"))
                        .map(|versions| {
                            versions
                                .flatten()
                                .map(|version| {
                                    version.path().join("bin/Hostx64/x64/rc.exe")
                                })
                                .filter(|path| path.is_file())
                                .collect::<Vec<PathBuf>>()
                        })
                        .unwrap_or_default()
                })
                .collect()
        })
        .unwrap_or_default();
    toolsets.sort();
    toolsets.pop()
}

/// Embeds assets/DingScareStudio.ico, which tools/build-studio.ps1 renders from logo.png.
fn embed_icon() {
    println!("cargo:rerun-if-env-changed=RC");
    let icon = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR"))
        .join("assets/DingScareStudio.ico");
    println!("cargo:rerun-if-changed={}", icon.display());
    if !icon.is_file() {
        println!(
            "cargo:warning={} is missing; the exe gets no icon (run tools/build-studio.ps1)",
            icon.display()
        );
        return;
    }
    let Some(rc) = find_rc() else {
        println!("cargo:warning=rc.exe not found; the exe gets no icon");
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
