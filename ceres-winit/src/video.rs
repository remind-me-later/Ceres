use anyhow::Context as _;
use ceres_std::wgpu_renderer::wgpu;
use ceres_std::{ShaderOption, wgpu_renderer::PipelineWrapper};
use std::sync::Arc;

pub struct State<'a> {
    config: wgpu::SurfaceConfiguration,
    device: wgpu::Device,
    gb_screen: PipelineWrapper<{ ceres_std::PX_WIDTH as u32 }, { ceres_std::PX_HEIGHT as u32 }>,
    new_shader_option: Option<ShaderOption>,
    new_size: Option<winit::dpi::PhysicalSize<u32>>,
    pixel_perfect: bool,
    queue: wgpu::Queue,
    size: winit::dpi::PhysicalSize<u32>,
    surface: wgpu::Surface<'a>,
    window: Arc<winit::window::Window>,
}

impl State<'_> {
    pub async fn new(
        window: winit::window::Window,
        shader_option: ShaderOption,
        pixel_perfect: bool,
    ) -> anyhow::Result<Self> {
        let size = window.inner_size();
        let instance = wgpu::Instance::default();
        let window = Arc::new(window);

        // # Safety
        //
        // The surface needs to live as long as the window that created it.
        // State owns the window so this should be safe.
        let surface = instance.create_surface(Arc::clone(&window))?;

        let adapter = instance
            .request_adapter(&wgpu::RequestAdapterOptions {
                power_preference: wgpu::PowerPreference::LowPower,
                compatible_surface: Some(&surface),
                force_fallback_adapter: false,
                apply_limit_buckets: false,
            })
            .await
            .context("unable to obtain wgpu adapter")?;

        let (device, queue) = adapter
            .request_device(&wgpu::DeviceDescriptor {
                memory_hints: wgpu::MemoryHints::MemoryUsage,
                ..Default::default()
            })
            .await?;

        let surface_caps = surface.get_capabilities(&adapter);

        let surface_format = surface_caps
            .formats
            .first()
            .copied()
            .context("no supported surface formats")?
            .remove_srgb_suffix();

        let config = wgpu::SurfaceConfiguration {
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
            format: surface_format,
            color_space: wgpu::SurfaceColorSpace::Auto,
            width: size.width,
            height: size.height,
            present_mode: wgpu::PresentMode::AutoVsync,
            alpha_mode: wgpu::CompositeAlphaMode::Auto,
            view_formats: vec![],
            desired_maximum_frame_latency: 1,
        };

        surface.configure(&device, &config);

        let gb_screen_renderer = PipelineWrapper::new(&device, config.format, shader_option.into());

        Ok(Self {
            surface,
            device,
            queue,
            window,
            config,
            size,
            gb_screen: gb_screen_renderer,
            new_size: None,
            new_shader_option: None,
            pixel_perfect,
        })
    }

    pub fn render(&mut self) {
        if let Some(scaling) = self.new_shader_option.take() {
            self.gb_screen.shader_option(&self.queue, scaling.into());
        }

        if let Some(new_size) = self.new_size.take() {
            self.gb_screen.resize(
                self.pixel_perfect,
                &self.queue,
                new_size.width,
                new_size.height,
            );
            self.size = new_size;
            self.config.width = new_size.width;
            self.config.height = new_size.height;
            self.surface.configure(&self.device, &self.config);
        }

        // As wgpu says to: a frame that cannot be had now is skipped, and an
        // outdated surface configured again for the next.
        let output = match self.surface.get_current_texture() {
            wgpu::CurrentSurfaceTexture::Success(surface_texture)
            | wgpu::CurrentSurfaceTexture::Suboptimal(surface_texture) => surface_texture,
            wgpu::CurrentSurfaceTexture::Timeout | wgpu::CurrentSurfaceTexture::Occluded => return,
            wgpu::CurrentSurfaceTexture::Outdated => {
                self.surface.configure(&self.device, &self.config);
                return;
            }
            #[expect(
                clippy::panic,
                reason = "a lost surface (or device) would have to be created again, which is not done"
            )]
            err @ (wgpu::CurrentSurfaceTexture::Lost | wgpu::CurrentSurfaceTexture::Validation) => {
                panic!("Surface error: {err:?}")
            }
        };

        let view = output
            .texture
            .create_view(&wgpu::TextureViewDescriptor::default());

        {
            let mut encoder = self
                .device
                .create_command_encoder(&wgpu::CommandEncoderDescriptor { label: None });

            {
                let mut render_pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                        view: &view,
                        resolve_target: None,
                        ops: wgpu::Operations {
                            load: wgpu::LoadOp::Clear(wgpu::Color::BLACK),
                            store: wgpu::StoreOp::Store,
                        },
                        depth_slice: None,
                    })],
                    ..Default::default()
                });

                self.gb_screen.paint(&mut render_pass);
            }

            self.queue.submit(core::iter::once(encoder.finish()));
        }

        self.queue.present(output);
    }

    pub const fn resize(&mut self, new_size: winit::dpi::PhysicalSize<u32>) {
        self.new_size = Some(new_size);
    }

    pub fn update_texture(&mut self, rgba: &[u8]) {
        self.gb_screen.upload_frame(&self.queue, rgba);
    }

    pub const fn window(&self) -> &Arc<winit::window::Window> {
        &self.window
    }
}
