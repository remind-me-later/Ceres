use crate::{PX_HEIGHT, PX_WIDTH, ppu::color_palette::Rgb};
use alloc::{boxed::Box, vec};

pub(super) struct RgbaBuf {
    data: Box<[u8; Self::RGB_BUF_SIZE as usize]>,
}

impl Default for RgbaBuf {
    fn default() -> Self {
        #[expect(
            clippy::unwrap_used,
            reason = "RGB_BUF_SIZE is a constant, so this will never panic."
        )]
        Self {
            data: vec![0xff; Self::RGB_BUF_SIZE as usize]
                .into_boxed_slice()
                .try_into()
                .unwrap(),
        }
    }
}

impl RgbaBuf {
    const BPP: u32 = 4; // bytes per pixel
    const PX_TOTAL: u16 = PX_WIDTH as u16 * PX_HEIGHT as u16;
    const RGB_BUF_SIZE: u32 = Self::PX_TOTAL as u32 * Self::BPP;

    pub(super) fn clear(&mut self) {
        for i in 0..self.data.len() {
            self.data[i] = 0xff;
        }
    }

    #[must_use]
    pub(super) const fn pixel_data(&self) -> &[u8] {
        self.data.as_slice()
    }

    #[must_use]
    pub(super) const fn px(&self, index: u32) -> Rgb {
        let base = (index * Self::BPP) as usize;
        Rgb {
            r: self.data[base],
            g: self.data[base + 1],
            b: self.data[base + 2],
        }
    }

    pub(super) fn set_px(&mut self, index: u32, rgb: Rgb) {
        let base = (index * Self::BPP) as usize;
        self.data[base] = rgb.r;
        self.data[base + 1] = rgb.g;
        self.data[base + 2] = rgb.b;
    }
}
