use std::ffi::CString;
use std::path::{Path, PathBuf};

unsafe extern "C" {
    fn ds_set_env(name: *const std::os::raw::c_char, value: *const std::os::raw::c_char);
    fn ds_screenshot_start(
        path: *const std::os::raw::c_char,
        delay_ms: i32,
        width: i32,
        height: i32,
        tabs: i32,
        space: i32,
        click_x: i32,
        click_y: i32,
    );
    fn ds_screenshot_status() -> i32;
    fn ds_screenshot_width() -> i32;
    fn ds_screenshot_height() -> i32;
    fn ds_screenshot_dpr() -> f64;
}

/// Screenshot flags parsed from the command line.
#[derive(Debug, Clone)]
pub struct Options {
    pub path: PathBuf,
    pub delay_ms: u64,
    pub scale: f32,
    pub size: Option<(u32, u32)>,
    pub tab: Option<i32>,
    pub dialog: Option<i32>,
    pub tabs: i32,
    pub space: bool,
    pub click: Option<(i32, i32)>,
}

/// Parses `--screenshot` and its modifiers. Returns `None` when the flag is absent.
pub fn parse(args: &[String]) -> Result<Option<Options>, String> {
    if !args.iter().any(|argument| argument == "--screenshot") {
        return Ok(None);
    }
    let mut path: Option<PathBuf> = None;
    let mut delay_ms: u64 = 500;
    let mut scale: Option<f32> = None;
    let mut size: Option<(u32, u32)> = None;
    let mut tab: Option<i32> = None;
    let mut dialog: Option<i32> = None;
    let mut tabs: i32 = 0;
    let mut space = false;
    let mut click: Option<(i32, i32)> = None;

    let mut index = 1;
    while index < args.len() {
        let flag = args[index].as_str();
        match flag {
            "--screenshot" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--screenshot needs a file path")?;
                path = Some(PathBuf::from(value));
            }
            "--screenshot-delay-ms" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--screenshot-delay-ms needs a number")?;
                delay_ms = value
                    .parse::<u64>()
                    .map_err(|error| format!("--screenshot-delay-ms: {error}"))?;
            }
            "--screenshot-scale" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--screenshot-scale needs a number")?;
                let parsed = value
                    .parse::<f32>()
                    .map_err(|error| format!("--screenshot-scale: {error}"))?;
                if !(parsed > 0.0) {
                    return Err("--screenshot-scale must be greater than 0".to_string());
                }
                scale = Some(parsed);
            }
            "--screenshot-size" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--screenshot-size needs WxH")?;
                size = Some(parse_size(value)?);
            }
            "--screenshot-tab" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--screenshot-tab needs a tab name")?;
                tab = Some(parse_tab(value)?);
            }
            "--screenshot-dialog" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--screenshot-dialog needs a name")?;
                dialog = Some(parse_dialog(value)?);
            }
            "--screenshot-tabs" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--screenshot-tabs needs a number")?;
                tabs = value
                    .parse::<i32>()
                    .map_err(|error| format!("--screenshot-tabs: {error}"))?;
                if tabs < 0 {
                    return Err("--screenshot-tabs must not be negative".to_string());
                }
            }
            "--screenshot-space" => space = true,
            "--screenshot-click" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--screenshot-click needs X,Y")?;
                let (x, y) = value
                    .split_once(',')
                    .ok_or_else(|| format!("--screenshot-click: expected X,Y, got {value}"))?;
                let x = x
                    .trim()
                    .parse::<i32>()
                    .map_err(|error| format!("--screenshot-click X: {error}"))?;
                let y = y
                    .trim()
                    .parse::<i32>()
                    .map_err(|error| format!("--screenshot-click Y: {error}"))?;
                click = Some((x, y));
            }
            // Handled in main; accepted here so screenshot runs can also enable it.
            "--debug-input" => {}
            other => return Err(format!("unsupported argument {other}")),
        }
        index += 1;
    }

    let Some(path) = path else {
        return Ok(None);
    };
    Ok(Some(Options {
        path,
        delay_ms,
        scale: scale.unwrap_or(1.0),
        size,
        tab,
        dialog,
        tabs,
        space,
        click,
    }))
}

fn parse_tab(value: &str) -> Result<i32, String> {
    let index = match value.to_ascii_lowercase().as_str() {
        "image" => 0,
        "audio" => 1,
        "flipbook" => 2,
        "library" => 3,
        "maintenance" => 4,
        "release" | "developer" => 5,
        other => {
            return Err(format!(
                "--screenshot-tab: expected image, audio, flipbook, library, maintenance or release, got {other}"
            ));
        }
    };
    Ok(index)
}

fn parse_dialog(value: &str) -> Result<i32, String> {
    match value.to_ascii_lowercase().as_str() {
        "edit" => Ok(0),
        other => Err(format!("--screenshot-dialog: expected edit, got {other}")),
    }
}

fn parse_size(value: &str) -> Result<(u32, u32), String> {
    let (width, height) = value
        .split_once(['x', 'X'])
        .ok_or_else(|| format!("--screenshot-size: expected WxH, got {value}"))?;
    let width = width
        .parse::<u32>()
        .map_err(|error| format!("--screenshot-size width: {error}"))?;
    let height = height
        .parse::<u32>()
        .map_err(|error| format!("--screenshot-size height: {error}"))?;
    if width == 0 || height == 0 {
        return Err("--screenshot-size: width and height must be non-zero".to_string());
    }
    Ok((width, height))
}

/// Must run before `QApp::new()` creates the QGuiApplication.
pub fn apply_environment(options: &Options) {
    // Deterministic output size: scale 1.0 unless the user asked otherwise.
    set_env("QT_SCALE_FACTOR", &options.scale.to_string());
    let platform = std::env::var("QT_QPA_PLATFORM").unwrap_or_default();
    if platform.eq_ignore_ascii_case("offscreen") {
        // The offscreen platform has no GPU context. Without the software backend
        // the scene graph is not rendered and grabWindow returns a black image.
        if std::env::var_os("QT_QUICK_BACKEND").is_none() {
            set_env("QT_QUICK_BACKEND", "software");
        }
        // The offscreen platform has no system font database; point it at the
        // platform fonts so text is not drawn as placeholder boxes.
        if std::env::var_os("QT_QPA_FONTDIR").is_none() {
            let fonts = if cfg!(windows) {
                "C:/Windows/Fonts"
            } else {
                "/usr/share/fonts"
            };
            if std::path::Path::new(fonts).is_dir() {
                set_env("QT_QPA_FONTDIR", fonts);
            }
        }
    }
}

/// Updates both the process environment and the C runtime copy Qt reads.
fn set_env(name: &str, value: &str) {
    let name_c = CString::new(name).unwrap_or_default();
    let value_c = CString::new(value).unwrap_or_default();
    unsafe {
        ds_set_env(name_c.as_ptr(), value_c.as_ptr());
    }
}

/// Arms the grab. The C++ side waits for frameSwapped, then the delay, then grabs.
pub fn start(options: &Options) {
    let path = options.path.to_string_lossy();
    let c_path = CString::new(path.as_bytes()).unwrap_or_default();
    let (width, height) = options.size.unwrap_or((0, 0));
    // Injected keys start 400 ms after the first frame, 70 ms apart, so the grab waits for the last one.
    let mut delay = options.delay_ms;
    if options.tabs > 0 || options.space || options.click.is_some() {
        delay = delay.max(400 + options.tabs.max(0) as u64 * 70 + 500);
    }
    let (click_x, click_y) = options.click.unwrap_or((-1, -1));
    unsafe {
        ds_screenshot_start(
            c_path.as_ptr(),
            delay.min(i32::MAX as u64) as i32,
            width.min(i32::MAX as u32) as i32,
            height.min(i32::MAX as u32) as i32,
            options.tabs,
            options.space as i32,
            click_x,
            click_y,
        );
    }
}

/// Prints the result and returns the process exit code.
pub fn finish(options: &Options) -> i32 {
    let status = unsafe { ds_screenshot_status() };
    if status != 0 {
        eprintln!("screenshot failed (status {status})");
        return if status > 0 { status } else { 1 };
    }
    let absolute = absolute_path(&options.path);
    let width = unsafe { ds_screenshot_width() };
    let height = unsafe { ds_screenshot_height() };
    let dpr = unsafe { ds_screenshot_dpr() };
    println!("{}", absolute.display());
    println!(
        "{width}x{height} (devicePixelRatio {dpr}, tab {})",
        tab_name(options.tab.unwrap_or(0))
    );
    0
}

fn tab_name(index: i32) -> &'static str {
    match index {
        1 => "audio",
        2 => "flipbook",
        3 => "library",
        4 => "maintenance",
        5 => "release",
        _ => "image",
    }
}

fn absolute_path(path: &Path) -> PathBuf {
    let resolved = std::fs::canonicalize(path).unwrap_or_else(|_| {
        if path.is_absolute() {
            path.to_path_buf()
        } else {
            std::env::current_dir()
                .map(|cwd| cwd.join(path))
                .unwrap_or_else(|_| path.to_path_buf())
        }
    });
    // Windows canonicalize returns \\?\C:\...; print the plain absolute path.
    let text = resolved.to_string_lossy();
    match text.strip_prefix("\\\\?\\") {
        Some(stripped) => PathBuf::from(stripped),
        None => resolved,
    }
}
