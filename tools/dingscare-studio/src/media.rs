//! GIF and video to flipbook sheet, mirroring tools/make_flipbook.py.

use crate::core::{self, FlipbookFields, Repo};
use image::codecs::gif::GifDecoder;
use image::imageops::FilterType;
use image::{AnimationDecoder, RgbaImage};
use std::fs::{self, File};
use std::io::BufReader;
use std::path::{Path, PathBuf};
use std::process::Command;

pub const MAX_SHEET: u32 = 2048;
pub const MAX_DURATION: f64 = 10.0;
const POWERS: [u32; 7] = [1, 2, 4, 8, 16, 32, 64];

pub struct BuildReport {
    pub sheet: PathBuf,
    pub frames: usize,
    pub columns: u32,
    pub rows: u32,
    pub duration: f64,
    pub width: u32,
    pub height: u32,
    pub toc_changed: bool,
}

fn is_gif(path: &Path) -> bool {
    path.extension()
        .and_then(|value| value.to_str())
        .is_some_and(|value| value.eq_ignore_ascii_case("gif"))
}

pub fn choose_grid(
    count: usize,
    frame_width: u32,
    frame_height: u32,
) -> Result<(u32, u32), String> {
    let mut candidates = Vec::new();
    for columns in POWERS {
        if columns.saturating_mul(frame_width) > MAX_SHEET {
            break;
        }
        let mut rows: u32 = 1;
        while (rows as usize) * (columns as usize) < count {
            rows *= 2;
        }
        if rows.saturating_mul(frame_height) > MAX_SHEET {
            continue;
        }
        candidates.push((columns, rows));
    }
    candidates.sort_by_key(|(columns, rows)| {
        let cells = columns * rows;
        (cells as usize - count, std::cmp::Reverse(*columns))
    });
    candidates
        .into_iter()
        .next()
        .ok_or_else(|| format!("Frame size {frame_width}x{frame_height} does not fit a {MAX_SHEET}px sheet for {count} frames"))
}

fn compose_sheet(frames: &[RgbaImage], columns: u32, rows: u32, size: u32) -> RgbaImage {
    let mut sheet = RgbaImage::new(columns * size, rows * size);
    for (index, frame) in frames.iter().enumerate() {
        let offset_x = (index as u32 % columns) * size;
        let offset_y = (index as u32 / columns) * size;
        for y in 0..size {
            for x in 0..size {
                let pixel = frame.get_pixel(x, y);
                sheet.put_pixel(offset_x + x, offset_y + y, *pixel);
            }
        }
    }
    sheet
}

fn max_cells(size: u32) -> usize {
    ((MAX_SHEET / size) * (MAX_SHEET / size)) as usize
}

fn sample_evenly(frames: Vec<RgbaImage>, limit: usize) -> Vec<RgbaImage> {
    if frames.len() <= limit || limit < 2 {
        return frames;
    }
    let step = (frames.len() - 1) as f64 / (limit - 1) as f64;
    let mut sampled = Vec::with_capacity(limit);
    for index in 0..limit {
        let source = (index as f64 * step).round() as usize;
        sampled.push(frames[source].clone());
    }
    sampled
}

fn load_gif(path: &Path, size: u32) -> Result<(Vec<RgbaImage>, f64), String> {
    let file = File::open(path).map_err(|e| format!("open {}: {e}", path.display()))?;
    let decoder = GifDecoder::new(BufReader::new(file)).map_err(|e| format!("read GIF: {e}"))?;
    let frames = decoder
        .into_frames()
        .collect_frames()
        .map_err(|e| format!("decode GIF: {e}"))?;
    if frames.len() < 2 {
        return Err("That image has one frame. Pick an animated GIF.".to_string());
    }
    let mut total_ms = 0.0;
    let mut resized = Vec::with_capacity(frames.len());
    for frame in frames {
        let (numerator, denominator) = frame.delay().numer_denom_ms();
        if denominator > 0 {
            total_ms += f64::from(numerator) / f64::from(denominator);
        }
        resized.push(image::imageops::resize(
            frame.buffer(),
            size,
            size,
            FilterType::Lanczos3,
        ));
    }
    if total_ms <= 0.0 {
        total_ms = resized.len() as f64 * 100.0;
    }
    Ok((sample_evenly(resized, max_cells(size)), total_ms / 1000.0))
}

fn probe_duration(path: &Path) -> Option<f64> {
    let output = Command::new("ffprobe")
        .args([
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
        ])
        .arg(path)
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    String::from_utf8_lossy(&output.stdout)
        .trim()
        .parse::<f64>()
        .ok()
}

fn load_video(path: &Path, size: u32) -> Result<(Vec<RgbaImage>, f64), String> {
    let seconds = probe_duration(path).unwrap_or(0.0);
    let limit = max_cells(size);
    let fps = if seconds > 0.0 {
        (limit as f64 / seconds).clamp(1.0, 30.0)
    } else {
        12.0
    };
    let temp = std::env::temp_dir().join(format!(
        "dingscare-studio-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|value| value.as_millis())
            .unwrap_or(0)
    ));
    fs::create_dir_all(&temp).map_err(|e| format!("create temp folder: {e}"))?;
    let pattern = temp.join("frame_%05d.png");
    let output = Command::new("ffmpeg")
        .args(["-v", "error", "-y", "-i"])
        .arg(path)
        .args([
            "-vf",
            &format!("fps={fps:.6}"),
            "-frames:v",
            &limit.to_string(),
        ])
        .arg(&pattern)
        .output()
        .map_err(|e| format!("start ffmpeg: {e}"))?;
    if !output.status.success() {
        let message = String::from_utf8_lossy(&output.stderr).trim().to_string();
        let _ = fs::remove_dir_all(&temp);
        return Err(format!("ffmpeg failed: {message}"));
    }
    let mut names: Vec<PathBuf> = fs::read_dir(&temp)
        .map_err(|e| format!("read temp folder: {e}"))?
        .filter_map(|entry| entry.ok().map(|entry| entry.path()))
        .filter(|path| path.extension().is_some_and(|extension| extension == "png"))
        .collect();
    names.sort();
    let mut frames = Vec::with_capacity(names.len());
    for name in &names {
        let frame = image::open(name).map_err(|e| format!("read frame {}: {e}", name.display()))?;
        let frame = frame.to_rgba8();
        frames.push(image::imageops::resize(
            &frame,
            size,
            size,
            FilterType::Lanczos3,
        ));
    }
    let _ = fs::remove_dir_all(&temp);
    if frames.is_empty() {
        return Err("No video frames were extracted.".to_string());
    }
    Ok((sample_evenly(frames, limit), seconds))
}

fn validate_text(field: &str, value: &str) -> Result<(), String> {
    if value.trim().is_empty() {
        return Err(format!("{field} is empty."));
    }
    if value.contains('\n') || value.contains('\r') {
        return Err(format!("{field} must stay on one line."));
    }
    Ok(())
}

pub fn build_from_media(
    repo: &Repo,
    input: &Path,
    asset_id: &str,
    size: u32,
    sound: &str,
) -> Result<BuildReport, String> {
    if !input.is_file() {
        return Err(format!("No file at {}", input.display()));
    }
    validate_text("Asset id", asset_id)?;
    validate_text("Sound path", sound)?;
    if !(size.is_power_of_two() && size > 0 && size <= MAX_SHEET) {
        return Err("Frame size must be a power of two.".to_string());
    }

    let (frames, seconds) = if is_gif(input) {
        load_gif(input, size)?
    } else {
        load_video(input, size)?
    };
    let (columns, rows) = choose_grid(frames.len(), size, size)?;
    let sheet = compose_sheet(&frames, columns, rows, size);

    let slug = core::slugify(input);
    let media_dir = repo.flipbook_dir();
    fs::create_dir_all(&media_dir).map_err(|e| format!("create {}: {e}", media_dir.display()))?;
    let sheet_path = media_dir.join(format!("{slug}.png"));
    sheet
        .save(&sheet_path)
        .map_err(|e| format!("write {}: {e}", sheet_path.display()))?;

    let duration = (seconds.clamp(0.1, MAX_DURATION) * 1000.0).round() / 1000.0;
    let texture = format!("Interface\\AddOns\\DingScare_UserMedia\\media\\flipbooks\\{slug}.png");
    let fields = FlipbookFields {
        id: asset_id.trim().to_string(),
        texture,
        sound: sound.trim().to_string(),
        duration,
        rows,
        columns,
        frames: frames.len() as u32,
        frame_width: size,
        frame_height: size,
    };
    let pack = repo.user_media_pack();
    core::ensure_header(&pack)?;
    core::write_lua(&pack, &fields.id, &core::lua_block(&fields))?;
    let toc_changed = core::ensure_toc_line(&repo.user_media_toc(), "Assets.lua")?;

    Ok(BuildReport {
        sheet: sheet_path,
        frames: frames.len(),
        columns,
        rows,
        duration,
        width: sheet.width(),
        height: sheet.height(),
        toc_changed,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn grid_matches_python_choices() {
        assert_eq!(choose_grid(22, 256, 256).unwrap(), (8, 4));
        assert_eq!(choose_grid(15, 512, 512).unwrap(), (4, 4));
        assert_eq!(choose_grid(1, 128, 128).unwrap(), (1, 1));
    }

    #[test]
    fn sheet_composition_keeps_alpha_and_offsets() {
        let mut a = RgbaImage::new(2, 2);
        let mut b = RgbaImage::new(2, 2);
        a.put_pixel(0, 0, image::Rgba([255, 0, 0, 255]));
        b.put_pixel(1, 1, image::Rgba([0, 0, 255, 128]));
        let sheet = compose_sheet(&[a, b], 1, 2, 2);
        assert_eq!(sheet.dimensions(), (2, 4));
        assert_eq!(*sheet.get_pixel(0, 0), image::Rgba([255, 0, 0, 255]));
        assert_eq!(*sheet.get_pixel(1, 3), image::Rgba([0, 0, 255, 128]));
    }
}
