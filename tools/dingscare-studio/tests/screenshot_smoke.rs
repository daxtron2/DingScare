//! Smoke tests for the self-screenshot mode.
//!
//! Runs the studio binary with `--screenshot`, then checks the PNG exists, is not
//! empty, is not a black frame, and has the requested pixel size. A second test
//! checks that different `--screenshot-tab` values produce different images.

use std::path::Path;
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

fn capture(png: &Path, extra: &[&str]) {
    let exe = env!("CARGO_BIN_EXE_dingscare_studio");
    let mut args: Vec<String> = vec![
        "--screenshot".into(),
        png.to_str().expect("temp path").into(),
        "--screenshot-size".into(),
        "900x700".into(),
        "--screenshot-scale".into(),
        "1.0".into(),
        "--screenshot-delay-ms".into(),
        "100".into(),
    ];
    args.extend(extra.iter().map(|value| value.to_string()));

    let mut child = Command::new(exe)
        .args(&args)
        .env("QT_QPA_PLATFORM", "offscreen")
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .expect("spawn dingscare_studio");

    let deadline = Instant::now() + Duration::from_secs(60);
    loop {
        if let Some(status) = child.try_wait().expect("try_wait") {
            assert!(status.success(), "screenshot exited with {status}");
            break;
        }
        if Instant::now() >= deadline {
            let _ = child.kill();
            let _ = child.wait();
            panic!("screenshot timed out");
        }
        std::thread::sleep(Duration::from_millis(50));
    }
}

fn temp_png(name: &str) -> std::path::PathBuf {
    let dir = std::env::temp_dir().join(format!(
        "dingscare-studio-screenshot-{}",
        std::process::id()
    ));
    std::fs::create_dir_all(&dir).expect("create temp dir");
    dir.join(name)
}

#[test]
fn screenshot_writes_a_non_blank_png_with_requested_size() {
    let png = temp_png("shot.png");
    capture(&png, &[]);

    let metadata = std::fs::metadata(&png).expect("PNG was written");
    assert!(metadata.len() > 0, "PNG is empty");

    let (width, height) = image::image_dimensions(&png).expect("PNG is readable");
    assert_eq!((width, height), (900, 700), "unexpected PNG size");

    let pixels = image::open(&png).expect("decode PNG").to_rgb8();
    assert!(
        pixels.pixels().any(|pixel| pixel.0 != [0, 0, 0]),
        "PNG is a black frame"
    );

    let _ = std::fs::remove_file(&png);
}

#[test]
fn screenshot_tab_changes_the_image() {
    let image_png = temp_png("image.png");
    let audio_png = temp_png("audio.png");
    capture(&image_png, &["--screenshot-tab", "image"]);
    capture(&audio_png, &["--screenshot-tab", "audio"]);

    let image_bytes = std::fs::read(&image_png).expect("image tab PNG");
    let audio_bytes = std::fs::read(&audio_png).expect("audio tab PNG");
    assert!(!image_bytes.is_empty() && !audio_bytes.is_empty());
    assert_ne!(
        image_bytes, audio_bytes,
        "image and audio tabs rendered the same frame"
    );

    let _ = std::fs::remove_file(&image_png);
    let _ = std::fs::remove_file(&audio_png);
}
