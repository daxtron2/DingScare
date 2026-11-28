//! Smoke test for the self-screenshot mode.
//!
//! Runs the studio binary with `--screenshot`, then checks the PNG exists, is not
//! empty, is not a black frame, and has the requested pixel size.

use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

#[test]
fn screenshot_writes_a_non_blank_png_with_requested_size() {
    let exe = env!("CARGO_BIN_EXE_dingscare_studio");
    let dir = std::env::temp_dir().join(format!(
        "dingscare-studio-screenshot-{}",
        std::process::id()
    ));
    std::fs::create_dir_all(&dir).expect("create temp dir");
    let png = dir.join("shot.png");

    let mut child = Command::new(exe)
        .args([
            "--screenshot",
            png.to_str().expect("temp path"),
            "--screenshot-size",
            "900x700",
            "--screenshot-scale",
            "1.0",
            "--screenshot-delay-ms",
            "100",
        ])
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

    let metadata = std::fs::metadata(&png).expect("PNG was written");
    assert!(metadata.len() > 0, "PNG is empty");

    let (width, height) = image::image_dimensions(&png).expect("PNG is readable");
    assert_eq!((width, height), (900, 700), "unexpected PNG size");

    let pixels = image::open(&png)
        .expect("decode PNG")
        .to_rgb8();
    assert!(
        pixels.pixels().any(|pixel| pixel.0 != [0, 0, 0]),
        "PNG is a black frame"
    );

    let _ = std::fs::remove_file(&png);
}
