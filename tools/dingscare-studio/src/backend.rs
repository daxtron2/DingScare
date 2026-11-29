//! QML backend: properties, slots, and worker threads for the studio.

use crate::core::{self, Repo};
use crate::media;
use qtbridge::{QmlObject, qobject};
use std::path::PathBuf;

struct Done {
    log: String,
    status: String,
    sheet: Option<String>,
}

fn optional_number(field: &str, value: &str) -> Result<Option<Option<f64>>, String> {
    let value = value.trim();
    if value.is_empty() {
        return Ok(Some(None));
    }
    value
        .parse::<f64>()
        .map(|value| Some(Some(value)))
        .map_err(|_| format!("{field} must be a number or empty."))
}

pub struct Backend {
    log: String,
    status: String,
    busy: bool,
    scares: String,
    sounds: String,
    sheet_path: String,
    repo_root: String,
    version: String,
    previewing: String,
    can_preview: bool,
    preview_child: Option<std::process::Child>,
    silence_path: String,
    can_silence: bool,
}

/// A silent clip the addon accepts, written on first use so a scare can hold "no audible sound".
const SILENCE_SOUND: &str = "silence.ogg";

fn write_silence(file: &std::path::Path) -> Result<(), String> {
    if let Some(parent) = file.parent() {
        std::fs::create_dir_all(parent)
            .map_err(|error| format!("create {}: {error}", parent.display()))?;
    }
    let mut command = std::process::Command::new("ffmpeg");
    command
        .args([
            "-y",
            "-v",
            "error",
            "-f",
            "lavfi",
            "-i",
            "anullsrc=r=44100:cl=mono",
            "-t",
            "1",
            "-c:a",
            "libvorbis",
            "-q:a",
            "0",
        ])
        .arg(file)
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        command.creation_flags(0x0800_0000);
    }
    let output = command
        .output()
        .map_err(|_| "Silence needs ffmpeg on PATH.".to_string())?;
    if !output.status.success() {
        return Err("ffmpeg could not write silence.ogg.".to_string());
    }
    Ok(())
}

impl Default for Backend {
    fn default() -> Self {
        Backend {
            log: "DingScare Studio\n".to_string(),
            status: "Ready.".to_string(),
            busy: false,
            scares: String::new(),
            sounds: String::new(),
            sheet_path: String::new(),
            repo_root: String::new(),
            version: String::new(),
            previewing: String::new(),
            can_preview: true,
            preview_child: None,
            silence_path: String::new(),
            can_silence: true,
        }
    }
}

impl Backend {
    fn append_log(&mut self, text: &str) {
        if !self.log.is_empty() && !self.log.ends_with('\n') {
            self.log.push('\n');
        }
        self.log.push_str(text.trim_end());
        self.log.push('\n');
        if self.log.len() > 60_000 {
            let keep_from = self.log.len() - 40_000;
            self.log = self.log[keep_from..].to_string();
        }
        self.log_changed();
    }

    fn refresh_state(&mut self) {
        match Repo::discover() {
            Ok(repo) => {
                self.repo_root = repo.root.to_string_lossy().to_string();
                self.version = core::toc_version(&repo.toc());
                self.version_changed();
                let scares = core::list_all(&repo);
                let number =
                    |value: Option<f64>| value.map(|value| format!("{value}")).unwrap_or_default();
                self.scares = scares
                    .iter()
                    .map(|scare| {
                        format!(
                            "{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}",
                            scare.id,
                            scare.kind,
                            scare.source,
                            scare.sound,
                            number(scare.duration),
                            number(scare.x),
                            number(scare.y),
                            number(scare.width),
                            number(scare.height)
                        )
                    })
                    .collect::<Vec<_>>()
                    .join("\n");
                self.scares_changed();
                self.sounds = core::list_sounds(&repo)
                    .iter()
                    .map(|name| format!("{name}\t{}", core::sound_game_path(name)))
                    .collect::<Vec<_>>()
                    .join("\n");
                self.sounds_changed();
                self.repo_root_changed();
            }
            Err(error) => {
                self.scares.clear();
                self.sounds.clear();
                self.scares_changed();
                self.sounds_changed();
                self.repo_root = error.clone();
                self.repo_root_changed();
            }
        }
    }

    fn start_job<F>(&mut self, label: &str, job: F)
    where
        F: FnOnce() -> Result<Done, String> + Send + 'static,
    {
        if self.busy {
            self.append_log("Another job is still running.");
            return;
        }
        self.busy = true;
        self.busy_changed();
        self.status = format!("{label}…");
        self.status_changed();
        self.append_log(&format!("== {label} =="));
        let handle = self.get_thread_handle();
        std::thread::spawn(move || {
            let result = job();
            handle.invoke_mut(move |backend: &mut Backend| backend.finish(result));
        });
    }

    fn finish(&mut self, result: Result<Done, String>) {
        match result {
            Ok(done) => {
                self.append_log(&done.log);
                self.status = done.status;
                if let Some(sheet) = done.sheet {
                    self.sheet_path = sheet;
                    self.sheet_path_changed();
                }
            }
            Err(error) => {
                self.append_log(&format!("ERROR: {error}"));
                self.status = "Failed. See output.".to_string();
            }
        }
        self.busy = false;
        self.status_changed();
        self.busy_changed();
        self.refresh_state();
    }
}

impl Drop for Backend {
    fn drop(&mut self) {
        if let Some(mut child) = self.preview_child.take() {
            let _ = child.kill();
            let _ = child.wait();
        }
    }
}

#[qobject(Singleton)]
impl Backend {
    qproperty!("log", Member = log, Notify = log_changed);
    qproperty!("status", Member = status, Notify = status_changed);
    qproperty!("busy", Member = busy, Notify = busy_changed);
    qproperty!("scares", Member = scares, Notify = scares_changed);
    qproperty!("sounds", Member = sounds, Notify = sounds_changed);
    qproperty!(
        "sheetPath",
        Member = sheet_path,
        Notify = sheet_path_changed
    );
    qproperty!("repoRoot", Member = repo_root, Notify = repo_root_changed);
    qproperty!("version", Member = version, Notify = version_changed);
    qproperty!("previewing", Member = previewing, Notify = previewing_changed);
    qproperty!("canPreview", Member = can_preview, Notify = can_preview_changed);
    qproperty!("silencePath", Member = silence_path, Notify = silence_path_changed);
    qproperty!("canSilence", Member = can_silence, Notify = can_silence_changed);

    #[qsignal]
    fn log_changed(&mut self);

    #[qsignal]
    fn status_changed(&mut self);

    #[qsignal]
    fn busy_changed(&mut self);

    #[qsignal]
    fn scares_changed(&mut self);

    #[qsignal]
    fn sounds_changed(&mut self);

    #[qsignal]
    fn sheet_path_changed(&mut self);

    #[qsignal]
    fn repo_root_changed(&mut self);

    #[qsignal]
    fn version_changed(&mut self);

    #[qsignal]
    fn previewing_changed(&mut self);

    #[qsignal]
    fn can_preview_changed(&mut self);

    #[qsignal]
    fn silence_path_changed(&mut self);

    #[qsignal]
    fn can_silence_changed(&mut self);

    #[qslot]
    fn refresh(&mut self) {
        self.refresh_state();
    }

    #[qslot]
    fn clear_log(&mut self) {
        self.log.clear();
        self.log_changed();
    }

    #[qslot]
    fn build(
        &mut self,
        media_path: &String,
        asset_id: &String,
        size: i32,
        sound: &String,
        auto_deploy: bool,
    ) {
        let media_path = media_path.trim().to_string();
        let asset_id = asset_id.trim().to_string();
        let sound = sound.trim().to_string();
        if media_path.is_empty() {
            self.append_log("Pick a GIF or video first.");
            return;
        }
        self.start_job("Building flipbook", move || {
            let repo = Repo::discover()?;
            let input = PathBuf::from(&media_path);
            let report = media::build_from_media(&repo, &input, &asset_id, size as u32, &sound)?;
            let mut log = format!(
                "Sheet:    {} ({}x{}, {} frames, {}x{} grid)\nDuration: {:.3} s\nPack:     {}",
                report.sheet.display(),
                report.width,
                report.height,
                report.frames,
                report.columns,
                report.rows,
                report.duration,
                repo.user_media_pack().display()
            );
            if report.toc_changed {
                log.push_str("\nTOC:      added Assets.lua");
            }
            let mut status = "Built. Deploy skipped.".to_string();
            if auto_deploy {
                match core::deploy(&repo, false) {
                    Ok(output) => {
                        log.push_str(&format!("\n\n{output}"));
                        status = "Built and deployed. Run /reload in game.".to_string();
                    }
                    Err(error) => {
                        log.push_str(&format!("\n\nDEPLOY ERROR: {error}"));
                        status = "Built, but deploy failed.".to_string();
                    }
                }
            }
            Ok(Done {
                log,
                status,
                sheet: Some(report.sheet.to_string_lossy().to_string()),
            })
        });
    }

    /// Takes one path per line so a multi-file picker or a multi-file drop can hand over a batch.
    #[qslot]
    fn import_sounds(&mut self, paths: &String) {
        let list: Vec<String> = paths
            .lines()
            .map(|line| line.trim().to_string())
            .filter(|line| !line.is_empty())
            .collect();
        if list.is_empty() {
            self.append_log("Pick one or more OGG or MP3 files first.");
            return;
        }
        self.start_job("Importing sounds", move || {
            let repo = Repo::discover()?;
            let mut log = String::new();
            let mut imported: Vec<String> = Vec::new();
            let mut skipped = 0;
            for path in &list {
                match core::import_sound(&repo, std::path::Path::new(path)) {
                    Ok(file) => {
                        let name = file
                            .file_name()
                            .and_then(|value| value.to_str())
                            .unwrap_or("sound")
                            .to_string();
                        log.push_str(&format!("Imported: {name}\n"));
                        imported.push(name);
                    }
                    Err(error) => {
                        skipped += 1;
                        log.push_str(&format!("Skipped:  {path}\n          {error}\n"));
                    }
                }
            }
            log.push_str(&format!("Folder:   {}\n", repo.sound_dir().display()));
            let status = match (imported.len(), skipped) {
                (1, 0) => format!("Imported {}.", imported[0]),
                (count, 0) => format!("Imported {count} sounds."),
                (count, skipped) => format!("Imported {count}, skipped {skipped}."),
            };
            Ok(Done {
                log,
                status,
                sheet: None,
            })
        });
    }

    #[qslot]
    fn delete_sound(&mut self, name: &String) {
        let name = name.trim().to_string();
        if name.is_empty() {
            self.append_log("Select a sound first.");
            return;
        }
        self.start_job("Deleting sound", move || {
            let repo = Repo::discover()?;
            let deleted = core::delete_sound(&repo, &name)?;
            Ok(Done {
                log: format!("Deleted: {}", deleted.display()),
                status: format!("Deleted {name}."),
                sheet: None,
            })
        });
    }

    #[qslot]
    fn create_image(
        &mut self,
        media_path: &String,
        asset_id: &String,
        duration: f64,
        sound: &String,
        auto_deploy: bool,
    ) {
        let media_path = media_path.trim().to_string();
        let asset_id = asset_id.trim().to_string();
        let sound = sound.trim().to_string();
        if media_path.is_empty() {
            self.append_log("Pick a PNG or JPEG first.");
            return;
        }
        self.start_job("Creating image scare", move || {
            let repo = Repo::discover()?;
            let report = core::create_image(
                &repo,
                std::path::Path::new(&media_path),
                &asset_id,
                duration,
                &sound,
            )?;
            let mut log = format!(
                "Image:    {}\nPack:     {}\nSound:    {}",
                report.image.display(),
                repo.user_media_pack().display(),
                sound
            );
            if report.toc_changed {
                log.push_str("\nTOC:      added Assets.lua");
            }
            let mut status = "Created. Deploy skipped.".to_string();
            if auto_deploy {
                match core::deploy(&repo, false) {
                    Ok(output) => {
                        log.push_str(&format!("\n\n{output}"));
                        status = "Created and deployed. Run /reload in game.".to_string();
                    }
                    Err(error) => {
                        log.push_str(&format!("\n\nDEPLOY ERROR: {error}"));
                        status = "Created, but deploy failed.".to_string();
                    }
                }
            }
            Ok(Done {
                log,
                status,
                sheet: None,
            })
        });
    }

    #[qslot]
    fn assign_sound(&mut self, asset_id: &String, sound: &String) {
        let asset_id = asset_id.trim().to_string();
        let sound = sound.trim().to_string();
        if asset_id.is_empty() {
            self.append_log("Select a scare first.");
            return;
        }
        if sound.is_empty() {
            self.append_log("Select a managed sound first.");
            return;
        }
        self.start_job("Assigning scare sound", move || {
            let repo = Repo::discover()?;
            let pack = core::set_scare_sound(&repo, &asset_id, &sound)?;
            Ok(Done {
                log: format!(
                    "Scare:   {asset_id}\nSound:   {sound}\nPack:    {}",
                    pack.display()
                ),
                status: format!("Updated sound for {asset_id}."),
                sheet: None,
            })
        });
    }

    #[qslot]
    fn save_scare(
        &mut self,
        asset_id: &String,
        sound: &String,
        duration: &String,
        x: &String,
        y: &String,
        width: &String,
        height: &String,
    ) {
        let asset_id = asset_id.trim().to_string();
        let sound = sound.trim().to_string();
        if asset_id.is_empty() {
            self.append_log("Select a scare first.");
            return;
        }
        let edit = core::ScareEdit {
            sound,
            duration: match optional_number("Duration", duration) {
                Ok(value) => value,
                Err(error) => {
                    self.append_log(&error);
                    return;
                }
            },
            x: match optional_number("X", x) {
                Ok(value) => value,
                Err(error) => {
                    self.append_log(&error);
                    return;
                }
            },
            y: match optional_number("Y", y) {
                Ok(value) => value,
                Err(error) => {
                    self.append_log(&error);
                    return;
                }
            },
            width: match optional_number("Width", width) {
                Ok(value) => value,
                Err(error) => {
                    self.append_log(&error);
                    return;
                }
            },
            height: match optional_number("Height", height) {
                Ok(value) => value,
                Err(error) => {
                    self.append_log(&error);
                    return;
                }
            },
        };
        self.start_job("Saving scare settings", move || {
            let repo = Repo::discover()?;
            let pack = core::update_scare(&repo, &asset_id, &edit)?;
            Ok(Done {
                log: format!("Scare:   {asset_id}\nPack:    {}", pack.display()),
                status: format!("Saved settings for {asset_id}."),
                sheet: None,
            })
        });
    }

    #[qslot]
    fn deploy(&mut self, purge: bool) {
        self.start_job(
            if purge {
                "Deploying with purge"
            } else {
                "Deploying"
            },
            move || {
                let repo = Repo::discover()?;
                let output = core::deploy(&repo, purge)?;
                Ok(Done {
                    log: output,
                    status: "Deployed. Run /reload in game.".to_string(),
                    sheet: None,
                })
            },
        );
    }

    #[qslot]
    fn remove(&mut self, asset_id: &String) {
        let id = asset_id.trim().to_string();
        if id.is_empty() {
            self.append_log("Select a scare first.");
            return;
        }
        self.start_job("Removing scare", move || {
            let repo = Repo::discover()?;
            let report = core::remove_scare(&repo, &id)?;
            let mut log = format!("Removed {id}: {} block(s).", report.blocks);
            for pack in &report.packs {
                log.push_str(&format!("\nPack:    {}", pack.display()));
            }
            for path in &report.deleted {
                log.push_str(&format!("\nDeleted: {}", path.display()));
            }
            for kept in &report.kept {
                log.push_str(&format!("\nKept:    {kept}"));
            }
            log.push_str("\nDeploy to apply the removal to the live addon.");
            Ok(Done {
                log,
                status: format!("Removed {id}."),
                sheet: None,
            })
        });
    }

    #[qslot]
    fn package_release(&mut self, version: &String) {
        let version = version.trim().to_string();
        self.start_job("Building release zips", move || {
            let repo = Repo::discover()?;
            let requested = if version.is_empty() {
                None
            } else {
                Some(version.as_str())
            };
            let report = core::package_release(&repo, requested)?;
            let mut log = format!("Version: {}\n", report.version);
            for (path, size) in &report.files {
                log.push_str(&format!(
                    "Wrote:   {} ({:.1} MB)\n",
                    path.display(),
                    *size as f64 / 1_048_576.0
                ));
            }
            for warning in &report.warnings {
                log.push_str(&format!("Warning: {warning}\n"));
            }
            log.push_str("Upload the zips from dist/ to the matching CurseForge projects.");
            Ok(Done {
                log,
                status: "Release zips built in dist/.".to_string(),
                sheet: None,
            })
        });
    }

    #[qslot]
    fn ensure_silence(&mut self) {
        let repo = match Repo::discover() {
            Ok(repo) => repo,
            Err(error) => {
                self.status = error;
                self.status_changed();
                return;
            }
        };
        let file = repo.sound_dir().join(SILENCE_SOUND);
        let mut created = false;
        if !file.is_file() {
            if let Err(error) = write_silence(&file) {
                self.can_silence = false;
                self.can_silence_changed();
                self.status = error;
                self.status_changed();
                return;
            }
            created = true;
        }
        let game_path = core::sound_game_path(SILENCE_SOUND);
        if self.silence_path != game_path {
            self.silence_path = game_path;
            self.silence_path_changed();
        }
        if !self.can_silence {
            self.can_silence = true;
            self.can_silence_changed();
        }
        if created {
            self.status = format!("Wrote {SILENCE_SOUND} into the sounds folder.");
            self.status_changed();
            self.refresh_state();
        }
    }

    #[qslot]
    fn preview_sound(&mut self, name: &String) {
        let name = name.trim().to_string();
        if name.is_empty() {
            return;
        }
        if self.previewing == name {
            self.stop_preview();
            return;
        }
        self.stop_preview();
        let repo = match Repo::discover() {
            Ok(repo) => repo,
            Err(error) => {
                self.status = error;
                self.status_changed();
                return;
            }
        };
        let file = repo.sound_dir().join(&name);
        if !file.is_file() {
            self.status = format!("{name} is not in the sounds folder.");
            self.status_changed();
            return;
        }
        let mut command = std::process::Command::new("ffplay");
        command
            .args(["-nodisp", "-autoexit", "-loglevel", "quiet", "-volume", "100"])
            .arg(&file)
            .stdin(std::process::Stdio::null())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null());
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            command.creation_flags(0x0800_0000);
        }
        match command.spawn() {
            Ok(child) => {
                self.preview_child = Some(child);
                self.previewing = name.clone();
                if !self.can_preview {
                    self.can_preview = true;
                    self.can_preview_changed();
                }
                self.previewing_changed();
                self.status = format!("Playing {name}.");
                self.status_changed();
            }
            Err(_) => {
                self.can_preview = false;
                self.can_preview_changed();
                self.status = "Audio preview needs ffplay on PATH.".to_string();
                self.status_changed();
            }
        }
    }

    #[qslot]
    fn stop_preview(&mut self) {
        if let Some(mut child) = self.preview_child.take() {
            let _ = child.kill();
            let _ = child.wait();
        }
        if !self.previewing.is_empty() {
            self.previewing.clear();
            self.previewing_changed();
            if self.status.starts_with("Playing ") {
                self.status = "Preview stopped.".to_string();
                self.status_changed();
            }
        }
    }

    #[qslot]
    fn poll_preview(&mut self) {
        let finished = match self.preview_child.as_mut() {
            Some(child) => matches!(child.try_wait(), Ok(Some(_))),
            None => false,
        };
        if finished {
            self.preview_child = None;
            self.previewing.clear();
            self.previewing_changed();
            if self.status.starts_with("Playing ") {
                self.status = "Ready.".to_string();
                self.status_changed();
            }
        }
    }

    #[qslot]
    fn run_tests(&mut self) {
        self.start_job("Running tests", move || {
            let repo = Repo::discover()?;
            let output = core::run_tests(&repo)?;
            Ok(Done {
                log: output,
                status: "Tests passed.".to_string(),
                sheet: None,
            })
        });
    }
}
