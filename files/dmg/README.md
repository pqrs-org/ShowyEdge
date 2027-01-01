# DMG layout

`layout-template.udif` contains the Finder window settings, background, and Applications link.
The packaging script copies the whole volume so the Finder background alias still resolves.

Run `make` in this directory to regenerate the template, or run this from the repository root:

```sh
make -C files/dmg
```

The generator renders the configured SF Symbol and its optional label with AppKit at 1× and 2× using the window dimensions in `layout.json`. The symbol's `x` and `y` set its center in points from the top-left corner. Adjust `pointSize` to resize the symbol proportionally. The label's `offsetY` measures the distance below the symbol's center in points.

Regeneration uses the Swift toolchain and macOS disk image tools. To generate a separate image for testing, pass an output path to `scripts/build-dmg-template.swift`.
Release builds use the checked-in template and macOS disk image tools.
