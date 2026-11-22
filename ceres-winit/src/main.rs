mod app;
mod video;

use ceres_std::cli::{CERES_STYLIZED, ORGANIZATION, QUALIFIER, clap::Parser as _};
use winit::event_loop::EventLoop;

fn main() -> anyhow::Result<()> {
    let args = ceres_std::cli::Cli::parse();

    let main_event_loop = { EventLoop::new()? };

    let project_dirs = directories::ProjectDirs::from(QUALIFIER, ORGANIZATION, CERES_STYLIZED)
        .ok_or_else(|| {
            anyhow::anyhow!("Failed to get project directories for '{CERES_STYLIZED}'")
        })?;

    let mut main_window = app::App::new(
        project_dirs,
        args.model(),
        args.file(),
        args.shader_option(),
        args.pixel_perfect(),
    )?;

    #[cfg(feature = "debugger")]
    if args.debugger() {
        main_window.start_debugger()?;
    }

    main_event_loop.run_app(&mut main_window)?;

    Ok(())
}
