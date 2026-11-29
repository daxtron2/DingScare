mod backend;
mod core;
mod media;
mod screenshot;

use qtbridge::QApp;

fn run_cli(args: &[String]) -> Result<(), String> {
    let repo = core::Repo::discover()?;
    match args[1].as_str() {
        "--list" => {
            for scare in core::list_all(&repo) {
                println!(
                    "{}\t{}\t{}\t{}",
                    scare.id, scare.kind, scare.source, scare.sound
                );
            }
            Ok(())
        }
        "--build" => {
            if args.len() < 6 {
                return Err(
                    "usage: dingscare-studio --build <media> <id> <size> <sound>".to_string(),
                );
            }
            let size = args[4].parse::<u32>().map_err(|e| format!("size: {e}"))?;
            let report = media::build_from_media(
                &repo,
                std::path::Path::new(&args[2]),
                &args[3],
                size,
                &args[5],
            )?;
            println!(
                "Sheet:    {} ({}x{}, {} frames, {}x{} grid)\nDuration: {:.3} s",
                report.sheet.display(),
                report.width,
                report.height,
                report.frames,
                report.columns,
                report.rows,
                report.duration
            );
            Ok(())
        }
        "--add-image" => {
            if args.len() < 6 {
                return Err(
                    "usage: dingscare-studio --add-image <file> <id> <duration> <sound>"
                        .to_string(),
                );
            }
            let duration = args[4]
                .parse::<f64>()
                .map_err(|e| format!("duration: {e}"))?;
            let report = core::create_image(
                &repo,
                std::path::Path::new(&args[2]),
                &args[3],
                duration,
                &args[5],
            )?;
            println!("Image:    {}", report.image.display());
            if report.toc_changed {
                println!("TOC:      added Assets.lua");
            }
            Ok(())
        }
        "--import-sound" => {
            if args.len() < 3 {
                return Err("usage: dingscare-studio --import-sound <file>".to_string());
            }
            let imported = core::import_sound(&repo, std::path::Path::new(&args[2]))?;
            println!("Imported: {}", imported.display());
            Ok(())
        }
        "--delete-sound" => {
            if args.len() < 3 {
                return Err("usage: dingscare-studio --delete-sound <name>".to_string());
            }
            let deleted = core::delete_sound(&repo, &args[2])?;
            println!("Deleted:  {}", deleted.display());
            Ok(())
        }
        "--assign-sound" => {
            if args.len() < 4 {
                return Err("usage: dingscare-studio --assign-sound <id> <sound>".to_string());
            }
            let pack = core::set_scare_sound(&repo, &args[2], &args[3])?;
            println!("Pack:  {}", pack.display());
            Ok(())
        }
        "--remove" => {
            if args.len() < 3 {
                return Err("usage: dingscare-studio --remove <id>".to_string());
            }
            let report = core::remove_scare(&repo, &args[2])?;
            println!("Removed {} block(s).", report.blocks);
            for path in report.deleted {
                println!("Deleted: {}", path.display());
            }
            Ok(())
        }
        "--package" => {
            let version = args.get(2).map(String::as_str);
            let report = core::package_release(&repo, version)?;
            println!("Version: {}", report.version);
            for (path, size) in &report.files {
                println!(
                    "Wrote:   {} ({:.1} MB)",
                    path.display(),
                    *size as f64 / 1_048_576.0
                );
            }
            for warning in &report.warnings {
                println!("Warning: {warning}");
            }
            Ok(())
        }
        "--deploy" => {
            let purge = args.iter().any(|arg| arg == "--purge");
            print!("{}", core::deploy(&repo, purge)?);
            Ok(())
        }
        other => Err(format!("unknown command {other}")),
    }
}

fn main() {
    // The single-file launcher hands over the repo it was started from, so a shortcut
    // with a foreign working directory still finds the packs.
    if let Some(root) = std::env::var_os("DINGSCARE_REPO") {
        let root = std::path::PathBuf::from(root);
        if root.join("DingScare").join("DingScare.toc").is_file() {
            let _ = std::env::set_current_dir(&root);
        }
    }
    let args: Vec<String> = std::env::args().collect();
    let screenshot = match screenshot::parse(&args) {
        Ok(options) => options,
        Err(error) => {
            eprintln!("{error}");
            std::process::exit(2);
        }
    };

    let debug_input = args.iter().any(|argument| argument == "--debug-input");
    if screenshot.is_none() && args.len() > 1 && !debug_input {
        match run_cli(&args) {
            Ok(()) => return,
            Err(error) => {
                eprintln!("{error}");
                std::process::exit(1);
            }
        }
    }

    if let Some(options) = &screenshot {
        screenshot::apply_environment(options);
    }

    let mut app = QApp::new();
    app.register::<backend::Backend>();
    if let Some((width, height)) = screenshot.as_ref().and_then(|options| options.size) {
        app.set_initial_property("screenshotWidth", &(width as i32));
        app.set_initial_property("screenshotHeight", &(height as i32));
    }
    if let Some(tab) = screenshot.as_ref().and_then(|options| options.tab) {
        app.set_initial_property("screenshotTab", &tab);
    }
    if let Some(dialog) = screenshot.as_ref().and_then(|options| options.dialog) {
        app.set_initial_property("screenshotDialog", &dialog);
    }
    if debug_input {
        app.set_initial_property("debugInput", &true);
    }
    app.load_qml(include_bytes!("Main.qml"));
    if let Some(options) = &screenshot {
        screenshot::start(options);
    }
    let _exit_code = app.run();
    if let Some(options) = &screenshot {
        let code = screenshot::finish(options);
        std::process::exit(code);
    }
}
