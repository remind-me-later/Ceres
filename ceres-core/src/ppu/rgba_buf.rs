use crate::{PX_HEIGHT, PX_WIDTH, ppu::color_palette::Rgb};
use {
    alloc::{boxed::Box, vec},
    core::mem,
};

/// The PPU's two frame buffers: the one the display draws into and the one
/// it presents. Nothing in the PPU reads back what they hold: drawing writes
/// a pixel or copies one pixel to another, presenting swaps the two and
/// clears the one drawn next, and the LCD turned off clears the one
/// presented. Only `pixel_data` gives their bytes out, to the frontend. So no
/// state of the PPU depends on them, and an operation on them changes nothing
/// else (`vblank-present-frame`, `lcd-off-clears-frame`).
#[derive(Default)]
#[cfg_attr(any(kani, test), derive(Clone))]
pub(super) struct Frames {
    drawn: RgbaBuf,
    presented: RgbaBuf,
}

impl Frames {
    /// Draws pixel `index`.
    pub(super) fn set_px(&mut self, index: u32, rgb: Rgb) {
        self.drawn.set_px(index, rgb);
    }

    /// Draws pixel `to` as pixel `from` was drawn.
    pub(super) fn copy_px(&mut self, from: u32, to: u32) {
        let rgb = self.drawn.px(from);
        self.drawn.set_px(to, rgb);
    }

    /// Presents the frame drawn, and clears the one to draw next.
    pub(super) fn present(&mut self) {
        mem::swap(&mut self.presented, &mut self.drawn);
        self.drawn.clear();
    }

    /// Clears the frame presented (the LCD turned off).
    pub(super) fn clear_presented(&mut self) {
        self.presented.clear();
    }

    /// The frame presented, for the frontend.
    #[must_use]
    pub(super) const fn pixel_data(&self) -> &[u8] {
        self.presented.pixel_data()
    }
}

#[cfg_attr(any(kani, test), derive(Clone))]
struct RgbaBuf {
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

    fn clear(&mut self) {
        for i in 0..self.data.len() {
            self.data[i] = 0xff;
        }
    }

    #[must_use]
    const fn pixel_data(&self) -> &[u8] {
        self.data.as_slice()
    }

    #[must_use]
    const fn px(&self, index: u32) -> Rgb {
        let base = (index * Self::BPP) as usize;
        Rgb {
            r: self.data[base],
            g: self.data[base + 1],
            b: self.data[base + 2],
        }
    }

    fn set_px(&mut self, index: u32, rgb: Rgb) {
        let base = (index * Self::BPP) as usize;
        self.data[base] = rgb.r;
        self.data[base + 1] = rgb.g;
        self.data[base + 2] = rgb.b;
    }
}
