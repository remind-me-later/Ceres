use crate::ppu::ColorCorrectionMode;
use core::array;

/// A colour's red, green and blue: 8-bit channels, or anything else kept per
/// channel.
#[derive(Clone, Copy)]
pub(crate) struct Rgb<T = u8> {
    pub r: T,
    pub g: T,
    pub b: T,
}

impl Rgb {
    pub(super) const BLACK: Self = Self::gray(0x00);

    const fn gray(level: u8) -> Self {
        Self {
            r: level,
            g: level,
            b: level,
        }
    }
}

// DMG palette colors RGB
pub(super) const GRAYSCALE_PALETTE: [Rgb; 4] = [
    Rgb::gray(0xFF),
    Rgb::gray(0xAA),
    Rgb::gray(0x55),
    Rgb::BLACK,
];

/// The range a channel is squeezed into by the reduced contrast modes.
#[derive(Clone, Copy)]
struct ChannelRange {
    low: u16,
    high: u16,
}

impl ChannelRange {
    #[expect(clippy::cast_possible_truncation, reason = "c is at most 255")]
    const fn squeeze(self, c: u16) -> u8 {
        (c * (self.high - self.low) / 255 + self.low) as u8
    }
}

const LOW_CONTRAST: Rgb<ChannelRange> = Rgb {
    r: ChannelRange { low: 45, high: 162 },
    g: ChannelRange { low: 41, high: 167 },
    b: ChannelRange { low: 38, high: 157 },
};

const REDUCED_CONTRAST: Rgb<ChannelRange> = Rgb {
    r: ChannelRange { low: 40, high: 220 },
    g: ChannelRange { low: 36, high: 224 },
    b: ChannelRange { low: 32, high: 216 },
};

// BCPS/OCPS bits
/// The index goes up after each write to the data register.
const SPEC_INCREMENT_B: u8 = 0x80;
/// The byte of palette RAM the data register accesses.
const SPEC_INDEX: u8 = 0x3F;

// CGB palette RAM
const PAL_RAM_SIZE: u8 = 0x20;
const PAL_RAM_SIZE_COLORS: u8 = PAL_RAM_SIZE * 3;

#[cfg_attr(kani, derive(PartialEq))]
#[cfg_attr(any(kani, test), derive(Clone))]
pub(crate) struct ColorPalette {
    // Rgb color ram
    buffer: [u8; PAL_RAM_SIZE_COLORS as usize],
    /// Bit 15 of each color, which the display ignores but the CPU reads back
    /// as written.
    bit15: [bool; PAL_RAM_SIZE as usize],
    spec: u8,
}

impl Default for ColorPalette {
    fn default() -> Self {
        Self {
            buffer: [0; PAL_RAM_SIZE_COLORS as usize],
            bit15: [false; PAL_RAM_SIZE as usize],
            spec: 0,
        }
    }
}

/// Any palette (Kani): its colours and the data register's index any, bit
/// 15 of each colour as at power-on, which the display ignores (Kani's
/// `[bool; N]` is built in a loop, past the harnesses' unwinding).
#[cfg(kani)]
impl kani::Arbitrary for ColorPalette {
    fn any() -> Self {
        Self {
            buffer: kani::any(),
            spec: kani::any(),
            ..Self::default()
        }
    }
}

impl ColorPalette {
    pub(crate) fn init_compat_palette(&mut self) {
        // White, light gray, dark gray and black in every palette.
        const GRAYS: [u8; 12] = [31, 31, 31, 21, 21, 21, 10, 10, 10, 0, 0, 0];
        let (palettes, _) = self.buffer.as_chunks_mut::<{ GRAYS.len() }>();
        palettes.fill(GRAYS);
    }
    /// The palette RAM as the CPU sees it: 32 colors, 2 bytes each.
    pub(crate) const RAW_SIZE: usize = PAL_RAM_SIZE as usize * 2;

    /// The palette RAM as the CPU sees it.
    #[must_use]
    pub(crate) fn raw(&self) -> [u8; Self::RAW_SIZE] {
        array::from_fn(|i| {
            #[expect(clippy::cast_possible_truncation, reason = "i < 64")]
            self.byte(i as u8)
        })
    }

    /// Loads the palette RAM as the CPU sees it (a state load).
    pub(crate) fn set_raw(&mut self, raw: &[u8; Self::RAW_SIZE]) {
        for (i, &val) in raw.iter().enumerate() {
            #[expect(clippy::cast_possible_truncation, reason = "i < 64")]
            self.set_byte(i as u8, val);
        }
    }

    #[must_use]
    pub(crate) const fn data(&self) -> u8 {
        self.byte(self.index())
    }

    /// The byte at `index` of the palette RAM.
    #[must_use]
    const fn byte(&self, index: u8) -> u8 {
        let i = (index as usize / 2) * 3;

        if index & 1 == 0 {
            // red and green
            let r = self.buffer[i];
            let g = self.buffer[i + 1] << 5;
            r | g
        } else {
            // green and blue
            let g = self.buffer[i + 1] >> 3;
            let b = self.buffer[i + 2] << 2;
            let bit15 = if self.bit15[index as usize / 2] {
                0x80
            } else {
                0
            };
            g | b | bit15
        }
    }

    #[must_use]
    const fn index(&self) -> u8 {
        self.spec & SPEC_INDEX
    }

    #[must_use]
    const fn is_increment_enabled(&self) -> bool {
        self.spec & SPEC_INCREMENT_B != 0
    }

    // For color correction values see: https://github.com/LIJI32/SameBoy/blob/master/Core/display.c#L355
    // TODO: should this be done on GPU?
    #[must_use]
    pub(crate) fn rgb(
        &self,
        palette: u8,
        color: u8,
        color_correction_mode: ColorCorrectionMode,
    ) -> Rgb {
        const fn scale_channel(c: u8) -> u8 {
            (c << 3) | (c >> 2)
        }

        let i = (palette as usize * 4 + color as usize) * 3;
        // The channels' five bits.
        let (r5, g5, b5) = (self.buffer[i], self.buffer[i + 1], self.buffer[i + 2]);

        if matches!(color_correction_mode, ColorCorrectionMode::Disabled) {
            return Rgb {
                r: scale_channel(r5),
                g: scale_channel(g5),
                b: scale_channel(b5),
            };
        }

        let (r, g, b) = (
            SCALE_CHANNEL_WITH_CURVE[r5 as usize],
            SCALE_CHANNEL_WITH_CURVE[g5 as usize],
            SCALE_CHANNEL_WITH_CURVE[b5 as usize],
        );

        if matches!(color_correction_mode, ColorCorrectionMode::CorrectCurves) {
            return Rgb { r, g, b };
        }

        // Green is mixed with a little blue.
        let mut corrected = Rgb { r, g, b };
        if g != b {
            let mix = if matches!(
                color_correction_mode,
                ColorCorrectionMode::ReduceContrast | ColorCorrectionMode::LowContrast
            ) {
                &GREEN_MIX_REDUCED
            } else {
                &GREEN_MIX_MODERN
            };
            corrected.g = mix[g5 as usize][b5 as usize];
        }

        match color_correction_mode {
            ColorCorrectionMode::LowContrast => squeeze_contrast(corrected, LOW_CONTRAST),
            ColorCorrectionMode::ReduceContrast => squeeze_contrast(corrected, REDUCED_CONTRAST),
            ColorCorrectionMode::ModernBoostContrast => boost_contrast(Rgb { r, g, b }, corrected),
            ColorCorrectionMode::ModernBalanced
            | ColorCorrectionMode::Disabled
            | ColorCorrectionMode::CorrectCurves => corrected,
        }
    }

    pub(crate) const fn set_data(&mut self, val: u8) {
        self.set_byte(self.index(), val);
        self.auto_increment();
    }

    /// Writes the byte at `index` of the palette RAM.
    const fn set_byte(&mut self, index: u8, val: u8) {
        let i = (index as usize / 2) * 3;

        if index & 1 == 0 {
            // red
            self.buffer[i] = val & 0x1F;
            // green
            let tmp = (self.buffer[i + 1] & 3) << 3;
            self.buffer[i + 1] = tmp | ((val & 0xE0) >> 5);
        } else {
            // green
            let tmp = self.buffer[i + 1] & 7;
            self.buffer[i + 1] = tmp | ((val & 3) << 3);
            // blue
            self.buffer[i + 2] = (val & 0x7C) >> 2;
            // unused bit
            self.bit15[index as usize / 2] = val & 0x80 != 0;
        }
    }

    /// A data write the PPU's palette access blocking dropped still advances
    /// the index.
    pub(crate) const fn auto_increment(&mut self) {
        if self.is_increment_enabled() {
            self.spec = (self.spec & SPEC_INCREMENT_B) | (self.index() + 1) & SPEC_INDEX;
        }
    }

    pub(crate) const fn set_spec(&mut self, val: u8) {
        self.spec = val;
    }

    #[must_use]
    pub(crate) const fn spec(&self) -> u8 {
        // Bit 6 reads 1.
        self.spec | 0x40
    }
}

/// Stretches the corrected colour `new` back to the brightest and darkest
/// channels of the uncorrected `old`.
#[expect(clippy::cast_possible_truncation)]
fn boost_contrast(old: Rgb, new: Rgb) -> Rgb {
    let Rgb { r, g, b } = old;
    let Rgb {
        r: mut new_r,
        g: mut new_g,
        b: mut new_b,
    } = new;

    let old_max = r.max(g.max(b));
    let new_max = new_r.max(new_g.max(new_b));
    if new_max != 0 {
        new_r = (u16::from(new_r) * u16::from(old_max) / u16::from(new_max)) as u8;
        new_g = (u16::from(new_g) * u16::from(old_max) / u16::from(new_max)) as u8;
        new_b = (u16::from(new_b) * u16::from(old_max) / u16::from(new_max)) as u8;
    }

    let old_min = r.min(g.min(b));
    let new_min = new_r.min(new_g.min(new_b));
    if new_min != 0xFF {
        new_r = 0xFF
            - ((0xFF - u16::from(new_r)) * (0xFF - u16::from(old_min))
                / (0xFF - u16::from(new_min))) as u8;
        new_g = 0xFF
            - ((0xFF - u16::from(new_g)) * (0xFF - u16::from(old_min))
                / (0xFF - u16::from(new_min))) as u8;
        new_b = 0xFF
            - ((0xFF - u16::from(new_b)) * (0xFF - u16::from(old_min))
                / (0xFF - u16::from(new_min))) as u8;
    }

    Rgb {
        r: new_r,
        g: new_g,
        b: new_b,
    }
}

/// Mixes a little of the other two channels into each one, then squeezes it
/// into its range.
const fn squeeze_contrast(rgb: Rgb, ranges: Rgb<ChannelRange>) -> Rgb {
    let (r, g, b) = (rgb.r as u16, rgb.g as u16, rgb.b as u16);
    Rgb {
        r: ranges.r.squeeze(r * 15 / 16 + (g + b) / 32),
        g: ranges.g.squeeze(g * 15 / 16 + (r + b) / 32),
        b: ranges.b.squeeze(b * 15 / 16 + (r + g) / 32),
    }
}

/// The channels' five bits on the colour curve (`ColorCorrectionMode::CorrectCurves`).
const SCALE_CHANNEL_WITH_CURVE: [u8; 32] = [
    0, 6, 12, 20, 28, 36, 45, 56, 66, 76, 88, 100, 113, 125, 137, 149, 161, 172, 182, 192, 202,
    210, 218, 225, 232, 238, 243, 247, 250, 252, 254, 255,
];

// Green mixed with a little blue, as SameBoy mixes it: green's and blue's
// five bits, on the curve, give green's channel
// `round(((g^γ * 3 + b^γ) / 4)^(1/γ))` (in 0 to 1, times 255), γ 2.2 for the
// reduced and low contrasts and 1.6 for the modern ones. Tabulated, as the
// emulator's dot runs in integers (`tests::green_mix_is_the_formula` checks
// every entry against the formula in `f32`).
#[rustfmt::skip]
const GREEN_MIX_REDUCED: [[u8; 32]; 32] = [
    [0, 3, 6, 11, 15, 19, 24, 30, 35, 40, 47, 53, 60, 67, 73, 79, 86, 92, 97, 102, 108, 112, 116, 120, 124, 127, 129, 132, 133, 134, 135, 136],
    [5, 6, 8, 12, 16, 20, 24, 30, 35, 41, 47, 53, 60, 67, 73, 79, 86, 92, 97, 102, 108, 112, 116, 120, 124, 127, 129, 132, 133, 134, 135, 136],
    [11, 11, 12, 15, 18, 21, 26, 31, 36, 41, 48, 54, 61, 67, 73, 80, 86, 92, 97, 103, 108, 112, 116, 120, 124, 127, 130, 132, 133, 134, 135, 136],
    [18, 18, 18, 20, 22, 25, 29, 34, 38, 43, 49, 55, 62, 68, 74, 81, 87, 93, 98, 103, 108, 113, 117, 121, 124, 127, 130, 132, 134, 135, 136, 136],
    [25, 25, 25, 26, 28, 30, 33, 37, 42, 46, 52, 57, 64, 70, 76, 82, 88, 94, 99, 104, 109, 114, 118, 121, 125, 128, 131, 133, 135, 136, 137, 137],
    [32, 32, 32, 33, 34, 36, 38, 42, 46, 50, 55, 60, 66, 72, 78, 84, 90, 95, 101, 106, 111, 115, 119, 123, 126, 129, 132, 134, 136, 137, 138, 138],
    [39, 40, 40, 40, 42, 43, 45, 48, 51, 55, 59, 64, 70, 75, 81, 87, 92, 98, 103, 108, 113, 117, 121, 124, 128, 131, 134, 136, 137, 138, 139, 140],
    [49, 49, 49, 50, 51, 52, 54, 56, 59, 62, 66, 70, 75, 80, 86, 91, 96, 102, 106, 111, 116, 120, 124, 127, 131, 134, 136, 138, 140, 141, 142, 142],
    [58, 58, 58, 59, 59, 60, 62, 64, 66, 69, 72, 76, 81, 86, 90, 95, 101, 105, 110, 115, 119, 123, 127, 130, 134, 137, 139, 141, 142, 143, 144, 145],
    [67, 67, 67, 67, 68, 69, 70, 72, 74, 76, 79, 83, 87, 91, 96, 101, 105, 110, 114, 119, 123, 127, 131, 134, 137, 140, 142, 144, 146, 147, 148, 148],
    [77, 77, 77, 78, 78, 79, 80, 81, 83, 85, 88, 91, 95, 99, 103, 107, 112, 116, 120, 124, 129, 132, 136, 139, 142, 145, 147, 149, 150, 151, 152, 152],
    [88, 88, 88, 88, 89, 89, 90, 91, 93, 95, 97, 100, 103, 107, 111, 115, 119, 123, 127, 131, 135, 138, 141, 144, 147, 150, 152, 154, 155, 156, 157, 157],
    [99, 99, 99, 99, 100, 100, 101, 102, 104, 105, 107, 110, 113, 116, 120, 123, 127, 131, 134, 138, 142, 145, 148, 151, 154, 156, 158, 160, 161, 162, 163, 163],
    [110, 110, 110, 110, 110, 111, 111, 112, 114, 115, 117, 119, 122, 125, 128, 131, 135, 139, 142, 145, 149, 152, 155, 157, 160, 162, 164, 166, 167, 168, 169, 169],
    [120, 120, 120, 120, 121, 121, 122, 123, 124, 125, 127, 129, 131, 134, 137, 140, 143, 147, 150, 153, 156, 159, 162, 164, 167, 169, 171, 173, 174, 175, 175, 176],
    [131, 131, 131, 131, 131, 132, 132, 133, 134, 135, 137, 139, 141, 143, 146, 149, 152, 155, 158, 161, 164, 167, 169, 172, 174, 176, 178, 180, 181, 182, 182, 183],
    [141, 141, 141, 141, 142, 142, 143, 143, 144, 145, 147, 149, 151, 153, 155, 158, 161, 164, 167, 169, 172, 175, 177, 180, 182, 184, 186, 187, 188, 189, 190, 190],
    [151, 151, 151, 151, 151, 152, 152, 153, 154, 155, 156, 158, 160, 162, 164, 167, 169, 172, 175, 177, 180, 182, 185, 187, 189, 191, 193, 194, 195, 196, 196, 197],
    [160, 160, 160, 160, 160, 160, 161, 161, 162, 163, 164, 166, 168, 170, 172, 174, 177, 180, 182, 185, 187, 189, 192, 194, 196, 198, 199, 201, 202, 202, 203, 203],
    [168, 168, 169, 169, 169, 169, 170, 170, 171, 172, 173, 174, 176, 178, 180, 182, 185, 187, 190, 192, 195, 197, 199, 201, 203, 205, 206, 207, 208, 209, 210, 210],
    [177, 177, 177, 177, 178, 178, 178, 179, 180, 180, 181, 183, 185, 186, 188, 190, 193, 195, 197, 200, 202, 204, 206, 208, 210, 212, 213, 214, 215, 216, 216, 217],
    [184, 184, 184, 184, 185, 185, 185, 186, 186, 187, 188, 190, 191, 193, 195, 197, 199, 201, 203, 206, 208, 210, 212, 214, 216, 217, 219, 220, 221, 221, 222, 222],
    [191, 191, 191, 191, 192, 192, 192, 193, 193, 194, 195, 196, 198, 200, 201, 203, 206, 208, 210, 212, 214, 216, 218, 220, 222, 223, 225, 226, 227, 227, 228, 228],
    [197, 197, 197, 198, 198, 198, 198, 199, 199, 200, 201, 202, 204, 205, 207, 209, 211, 213, 215, 217, 220, 221, 223, 225, 227, 228, 230, 231, 232, 232, 233, 233],
    [204, 204, 204, 204, 204, 204, 204, 205, 205, 206, 207, 208, 210, 211, 213, 215, 217, 219, 221, 223, 225, 227, 229, 230, 232, 234, 235, 236, 237, 237, 238, 238],
    [209, 209, 209, 209, 209, 209, 210, 210, 211, 211, 212, 213, 215, 216, 218, 220, 222, 224, 226, 228, 230, 231, 233, 235, 237, 238, 239, 240, 241, 242, 242, 242],
    [213, 213, 213, 213, 213, 214, 214, 214, 215, 216, 217, 218, 219, 221, 222, 224, 226, 228, 230, 232, 234, 235, 237, 239, 240, 242, 243, 244, 245, 245, 246, 246],
    [217, 217, 217, 217, 217, 217, 217, 218, 219, 219, 220, 221, 223, 224, 225, 227, 229, 231, 233, 235, 237, 238, 240, 242, 243, 245, 246, 247, 248, 248, 249, 249],
    [219, 219, 219, 219, 220, 220, 220, 221, 221, 222, 223, 224, 225, 226, 228, 230, 232, 233, 235, 237, 239, 241, 242, 244, 246, 247, 248, 249, 250, 251, 251, 251],
    [221, 221, 221, 221, 221, 222, 222, 222, 223, 223, 224, 225, 227, 228, 230, 231, 233, 235, 237, 239, 241, 242, 244, 246, 247, 249, 250, 251, 252, 252, 253, 253],
    [223, 223, 223, 223, 223, 223, 224, 224, 225, 225, 226, 227, 228, 230, 231, 233, 235, 237, 238, 240, 242, 244, 246, 247, 249, 250, 251, 252, 253, 254, 254, 254],
    [224, 224, 224, 224, 224, 224, 224, 225, 225, 226, 227, 228, 229, 231, 232, 234, 236, 237, 239, 241, 243, 245, 246, 248, 249, 251, 252, 253, 254, 254, 255, 255],
];
#[rustfmt::skip]
const GREEN_MIX_MODERN: [[u8; 32]; 32] = [
    [0, 3, 5, 8, 12, 15, 19, 24, 28, 32, 37, 42, 48, 53, 58, 63, 68, 72, 77, 81, 85, 88, 92, 95, 98, 100, 102, 104, 105, 106, 107, 107],
    [5, 6, 8, 11, 14, 17, 20, 25, 29, 33, 38, 43, 48, 53, 58, 63, 68, 73, 77, 81, 86, 89, 92, 95, 98, 101, 103, 104, 106, 106, 107, 108],
    [10, 11, 12, 14, 17, 20, 23, 27, 31, 35, 40, 45, 50, 55, 60, 65, 70, 74, 78, 83, 87, 90, 93, 96, 99, 102, 104, 105, 107, 107, 108, 109],
    [17, 17, 18, 20, 22, 25, 28, 31, 35, 39, 43, 48, 53, 58, 62, 67, 72, 77, 81, 85, 89, 92, 95, 98, 101, 104, 106, 107, 109, 109, 110, 111],
    [23, 24, 25, 26, 28, 30, 33, 36, 40, 43, 47, 52, 57, 61, 66, 70, 75, 80, 84, 88, 92, 95, 98, 101, 104, 106, 108, 110, 111, 112, 113, 113],
    [30, 30, 31, 32, 34, 36, 38, 42, 45, 48, 52, 56, 61, 65, 70, 74, 79, 83, 87, 91, 95, 98, 101, 104, 107, 109, 111, 113, 114, 115, 115, 116],
    [38, 38, 39, 40, 41, 43, 45, 48, 51, 54, 58, 61, 66, 70, 74, 79, 83, 87, 91, 95, 99, 102, 105, 108, 110, 113, 115, 116, 117, 118, 119, 119],
    [47, 47, 48, 49, 50, 51, 53, 56, 59, 61, 65, 69, 73, 77, 81, 85, 89, 93, 97, 100, 104, 107, 110, 113, 115, 118, 120, 121, 122, 123, 124, 124],
    [55, 55, 56, 57, 58, 59, 61, 64, 66, 69, 72, 75, 79, 83, 87, 91, 95, 99, 102, 106, 109, 112, 115, 118, 120, 123, 125, 126, 127, 128, 129, 129],
    [63, 64, 64, 65, 66, 67, 69, 71, 74, 76, 79, 82, 86, 90, 93, 97, 101, 105, 108, 112, 115, 118, 121, 123, 126, 128, 130, 131, 132, 133, 134, 134],
    [74, 74, 74, 75, 76, 77, 79, 81, 83, 85, 88, 91, 95, 98, 102, 105, 109, 112, 116, 119, 122, 125, 128, 130, 133, 135, 137, 138, 139, 140, 140, 141],
    [84, 84, 84, 85, 86, 87, 88, 90, 92, 94, 97, 100, 103, 107, 110, 113, 117, 120, 123, 127, 130, 133, 135, 138, 140, 142, 144, 145, 146, 147, 147, 148],
    [94, 95, 95, 96, 97, 98, 99, 101, 103, 105, 107, 110, 113, 116, 119, 123, 126, 129, 132, 135, 138, 141, 143, 146, 148, 150, 152, 153, 154, 155, 155, 156],
    [104, 105, 105, 106, 106, 107, 109, 110, 112, 114, 116, 119, 122, 125, 128, 131, 135, 138, 141, 143, 146, 149, 151, 154, 156, 158, 159, 161, 162, 162, 163, 163],
    [114, 115, 115, 116, 116, 117, 118, 120, 122, 124, 126, 128, 131, 134, 137, 140, 143, 146, 149, 152, 155, 157, 160, 162, 164, 166, 167, 168, 169, 170, 171, 171],
    [124, 125, 125, 126, 126, 127, 128, 130, 131, 133, 135, 138, 141, 143, 146, 149, 152, 155, 158, 160, 163, 165, 168, 170, 172, 174, 175, 176, 177, 178, 179, 179],
    [135, 135, 135, 135, 136, 137, 138, 140, 141, 143, 145, 147, 150, 152, 155, 158, 161, 164, 166, 169, 172, 174, 176, 178, 180, 182, 184, 185, 186, 186, 187, 187],
    [144, 144, 144, 145, 145, 146, 147, 149, 150, 152, 154, 156, 159, 161, 164, 166, 169, 172, 175, 177, 180, 182, 184, 186, 188, 190, 191, 192, 193, 194, 194, 195],
    [152, 152, 152, 153, 154, 154, 155, 157, 158, 160, 162, 164, 166, 169, 171, 174, 177, 180, 182, 185, 187, 189, 191, 193, 195, 197, 198, 199, 200, 201, 201, 202],
    [160, 161, 161, 161, 162, 163, 164, 165, 166, 168, 170, 172, 174, 177, 179, 182, 185, 187, 190, 192, 195, 197, 199, 201, 202, 204, 205, 207, 207, 208, 209, 209],
    [169, 169, 169, 170, 170, 171, 172, 173, 175, 176, 178, 180, 182, 185, 187, 190, 192, 195, 197, 200, 202, 204, 206, 208, 210, 211, 213, 214, 215, 215, 216, 216],
    [175, 176, 176, 176, 177, 178, 179, 180, 181, 183, 184, 186, 189, 191, 193, 196, 198, 201, 203, 206, 208, 210, 212, 214, 216, 217, 219, 220, 220, 221, 221, 222],
    [182, 182, 182, 183, 184, 184, 185, 186, 188, 189, 191, 193, 195, 197, 200, 202, 205, 207, 209, 212, 214, 216, 218, 220, 222, 223, 224, 225, 226, 227, 227, 228],
    [188, 188, 188, 189, 189, 190, 191, 192, 193, 195, 197, 198, 201, 203, 205, 208, 210, 213, 215, 217, 219, 221, 223, 225, 227, 228, 230, 231, 231, 232, 232, 233],
    [194, 194, 194, 195, 195, 196, 197, 198, 199, 201, 202, 204, 206, 209, 211, 213, 216, 218, 220, 222, 225, 227, 229, 230, 232, 234, 235, 236, 237, 237, 238, 238],
    [199, 199, 199, 200, 200, 201, 202, 203, 204, 205, 207, 209, 211, 213, 216, 218, 220, 223, 225, 227, 229, 231, 233, 235, 237, 238, 239, 240, 241, 242, 242, 242],
    [203, 203, 203, 204, 204, 205, 206, 207, 208, 210, 211, 213, 215, 217, 220, 222, 224, 227, 229, 231, 233, 235, 237, 239, 240, 242, 243, 244, 245, 245, 246, 246],
    [206, 206, 207, 207, 208, 208, 209, 210, 212, 213, 215, 216, 218, 221, 223, 225, 227, 230, 232, 234, 236, 238, 240, 242, 243, 245, 246, 247, 248, 248, 249, 249],
    [209, 209, 209, 210, 210, 211, 212, 213, 214, 215, 217, 219, 221, 223, 225, 227, 230, 232, 234, 236, 239, 240, 242, 244, 246, 247, 248, 249, 250, 251, 251, 251],
    [211, 211, 211, 211, 212, 212, 213, 214, 216, 217, 219, 220, 222, 225, 227, 229, 231, 234, 236, 238, 240, 242, 244, 245, 247, 249, 250, 251, 252, 252, 253, 253],
    [212, 212, 213, 213, 213, 214, 215, 216, 217, 219, 220, 222, 224, 226, 228, 231, 233, 235, 237, 239, 242, 243, 245, 247, 249, 250, 251, 252, 253, 254, 254, 254],
    [213, 213, 213, 214, 214, 215, 216, 217, 218, 219, 221, 223, 225, 227, 229, 231, 234, 236, 238, 240, 242, 244, 246, 248, 249, 251, 252, 253, 254, 254, 255, 255],
];

#[cfg(test)]
mod tests {
    use super::{ColorPalette, GREEN_MIX_MODERN, GREEN_MIX_REDUCED, SCALE_CHANNEL_WITH_CURVE};
    use crate::ppu::ColorCorrectionMode;

    /// Green mixed with blue, as SameBoy computes it.
    #[expect(
        clippy::float_arithmetic,
        clippy::cast_possible_truncation,
        clippy::cast_sign_loss,
        reason = "SameBoy's formula, in f32"
    )]
    fn green_mix(g: u8, b: u8, gamma: f32) -> u8 {
        (((f32::from(g) / 255.0)
            .powf(gamma)
            .mul_add(3.0, (f32::from(b) / 255.0).powf(gamma))
            / 4.0)
            .powf(1.0 / gamma)
            * 255.0)
            .round() as u8
    }

    #[test]
    fn green_mix_is_the_formula() {
        for (table, gamma) in [(&GREEN_MIX_REDUCED, 2.2), (&GREEN_MIX_MODERN, 1.6)] {
            for g in 0..32 {
                for b in 0..32 {
                    let (cg, cb) = (SCALE_CHANNEL_WITH_CURVE[g], SCALE_CHANNEL_WITH_CURVE[b]);
                    let want = if g == b { cg } else { green_mix(cg, cb, gamma) };
                    assert_eq!(table[g][b], want, "green {g}, blue {b}, gamma {gamma}");
                }
            }
        }
    }

    /// Game Boy Wars 3 writes palette bytes with bit 7 set and loops until the
    /// read-back matches.
    #[test]
    fn every_data_bit_reads_back() {
        let mut palette = ColorPalette::default();
        for index in 0..0x40 {
            for val in [0x00, 0x80, 0xCA, 0xFF] {
                palette.set_spec(index);
                palette.set_data(val);
                assert_eq!(palette.data(), val, "index {index:#04x}");
            }
        }
    }

    #[test]
    fn bit_15_does_not_change_the_color() {
        let mut palette = ColorPalette::default();
        palette.set_spec(1);
        palette.set_data(0x7C);
        let blue = palette.rgb(0, 0, ColorCorrectionMode::Disabled);
        palette.set_spec(1);
        palette.set_data(0xFC);
        let with_bit_15 = palette.rgb(0, 0, ColorCorrectionMode::Disabled);
        assert_eq!(
            (blue.r, blue.g, blue.b),
            (with_bit_15.r, with_bit_15.g, with_bit_15.b)
        );
    }
}
