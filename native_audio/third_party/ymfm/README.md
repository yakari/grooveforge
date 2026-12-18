# ymfm

Yamaha FM sound chip emulation by Aaron Giles, BSD 3-Clause (see `LICENSE`).

- Source: https://github.com/aaronsgiles/ymfm
- Commit: 7c14828549bcfc0fde5347aa32518eb25386d68b (2026-12-09)
- Used by: `native_audio/gf_chip_fm.cpp`, the YM2612 and YM3812 of the Chip
  module. It includes the `.cpp` files below through `../ymfm_unity.h`, so the build
  lists only `gf_chip_fm.cpp`.

Only the files the OPN and OPL families need are kept: `ymfm.h`,
`ymfm_fm.h`, `ymfm_fm.ipp`, `ymfm_opn.*`, `ymfm_opl.*`, `ymfm_adpcm.*`,
`ymfm_ssg.*`, `ymfm_pcm.*`.

One local change: `ymfm_fm.ipp` has an include guard (`YMFM_FM_IPP`), so
`ymfm_opn.cpp` and `ymfm_opl.cpp` can be included in the same translation
unit. Keep it when updating.

The licence asks for the copyright notice in the app's documentation: the
app shows it on its third-party licences page.
