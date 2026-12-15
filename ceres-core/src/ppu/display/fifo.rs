//! The background and object pixel FIFOs.

#[derive(Clone, Copy, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
#[cfg_attr(any(kani, feature = "verify"), derive(PartialEq))]
pub(super) struct Item {
    pub pixel: u8,
    pub palette: u8,
    pub priority: u8,
    pub bg_priority: bool,
}

/// An 8-entry ring, like SameBoy's `GB_fifo_t`.
#[derive(Clone, Copy, Default)]
#[cfg_attr(kani, derive(kani::Arbitrary))]
#[cfg_attr(any(kani, feature = "verify"), derive(PartialEq))]
pub(super) struct Fifo {
    items: [Item; 8],
    read_end: u8,
    size: u8,
}

impl Fifo {
    pub(super) const fn len(&self) -> u8 {
        self.size
    }

    pub(super) const fn is_empty(&self) -> bool {
        self.size == 0
    }

    /// Its front and length within its eight items, as the FIFO keeps them
    /// (mode 3's relation, which runs under Kani, in the co-simulation and
    /// in lean/).
    #[cfg_attr(
        not(any(kani, test, feature = "verify")),
        expect(
            dead_code,
            reason = "the relation's, and the proofs': Kani's, the tests' and lean/'s"
        )
    )]
    pub(super) const fn sound(&self) -> bool {
        self.read_end < 8 && self.size <= 8
    }

    /// The window insertion glitch (SameBoy's issue 278): the pixel before
    /// the front comes back blank and is all that is left.
    pub(super) fn rewind_to_blank_pixel(&mut self) {
        self.read_end = self.read_end.wrapping_sub(1) & 7;
        self.items[usize::from(self.read_end)] = Item::default();
        self.size = 1;
    }

    pub(super) const fn clear(&mut self) {
        self.read_end = 0;
        self.size = 0;
    }

    /// The front item. The ring's indices are masked and its count wraps,
    /// so that no FIFO makes it panic, sound or not: mode 3's hooks run it,
    /// and the glue's harnesses stub them from any FIFO
    /// (`glue-stubs-cover-hooks`). A sound FIFO with an item pops as ever.
    pub(super) fn pop(&mut self) -> Item {
        let item = self.items[usize::from(self.read_end & 7)];
        self.read_end = self.read_end.wrapping_add(1) & 7;
        self.size = self.size.wrapping_sub(1);
        item
    }

    pub(super) fn push_bg_row(
        &mut self,
        mut lower: u8,
        mut upper: u8,
        palette: u8,
        bg_priority: bool,
        flip_x: bool,
    ) {
        self.size = 8;
        #[expect(
            clippy::needless_range_loop,
            reason = "Aeneas (Lean) takes the FIFO: it models loops over ranges and indexing, not iterators"
        )]
        for i in 0..8 {
            let pixel = if flip_x {
                let p = (lower & 1) | ((upper & 1) << 1);
                lower >>= 1;
                upper >>= 1;
                p
            } else {
                let p = (lower >> 7) | ((upper >> 7) << 1);
                lower <<= 1;
                upper <<= 1;
                p
            };
            self.items[i] = Item {
                pixel,
                palette,
                priority: 0,
                bg_priority,
            };
        }
    }

    pub(super) fn overlay_object_row(
        &mut self,
        mut lower: u8,
        mut upper: u8,
        palette: u8,
        bg_priority: bool,
        priority: u8,
        flip_x: bool,
    ) {
        // Wrapping, as `pop`: no FIFO makes it panic.
        while self.size < 8 {
            self.items[usize::from(self.read_end.wrapping_add(self.size) & 7)] = Item::default();
            self.size += 1;
        }
        let flip_xor: u8 = if flip_x { 0 } else { 7 };
        for i in (0..8_u8).rev() {
            let pixel = (lower >> 7) | ((upper >> 7) << 1);
            let target = &mut self.items[usize::from(self.read_end.wrapping_add(i ^ flip_xor) & 7)];
            if pixel != 0 && (target.pixel == 0 || target.priority > priority) {
                *target = Item {
                    pixel,
                    palette,
                    priority,
                    bg_priority,
                };
            }
            lower <<= 1;
            upper <<= 1;
        }
    }
}

/// An object's pixel, drawn over the background.
#[derive(Clone, Copy)]
pub(super) struct ObjPixel {
    /// Colour id.
    pub pixel: u8,
    pub palette: u8,
}

/// One pixel as it reaches the LCD, before palette lookup.
#[derive(Clone, Copy)]
pub(super) struct PixelOut {
    pub lx: u8,
    /// Background colour id (already 0 when the background is disabled).
    pub bg_pixel: u8,
    pub bg_palette: u8,
    /// Object pixel, if one is drawn over the background.
    pub obj: Option<ObjPixel>,
}
