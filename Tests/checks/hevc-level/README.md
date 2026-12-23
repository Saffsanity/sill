# `hevc-level`

**Checks:** the frame rate a hardware session is told to expect (and the default that takes it back), the tier and level a stream declares, against what the hardware encoder declared itself at 17 sizes, rates and bitrates (16 agree, one is known to differ), and the rewrite of a VPS and an SPS, against sets that encoder made; a binary that links VideoToolbox is refused

**Compiles:** `Sources/SillHost/HEVCLevel.swift`
