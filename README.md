# Trazo.jl

[![CI](https://github.com/th85ac/Trazo.jl/actions/workflows/CI.yml/badge.svg)](https://github.com/th85ac/Trazo.jl/actions/workflows/CI.yml)

Lightweight 2D and 3D plotting in pure Julia, with direct SVG output and a Plots.jl-style API.

- **No dependencies** beyond the standard library (`Printf`, `Statistics`).
- **Fast to load**: no backend, no binaries, no GPU. A few small source files.
- **Made for documents**: crisp vector graphics for Typst, Quarto, LaTeX (via SVG), web pages and reports. SVGs show inline in VS Code, Jupyter and Pluto.
- **Familiar**: if you know Plots.jl, you already know most of Trazo.

<p align="center">
  <img src="docs/img/lines.svg" width="49%">
  <img src="docs/img/bars_grouped.svg" width="49%">
  <img src="docs/img/violin_box.svg" width="49%">
  <img src="docs/img/contour.svg" width="49%">
  <img src="docs/img/surface.svg" width="49%">
  <img src="docs/img/polar_rose.svg" width="49%">
  <img src="docs/img/twin_axis.svg" width="49%">
  <img src="docs/img/histogram_density.svg" width="49%">
</p>

## Design principles

Trazo has a deliberately narrow scope, and these rules are not negotiable:

1. **Pure Julia.** No C libraries, no binary artifacts, no external programs.
2. **Standard library only.** Trazo depends only on packages that ship with Julia (currently `Printf` and `Statistics`). Pull requests that add any other dependency will not be accepted, however useful the feature.
3. **SVG output only.** PNG, PDF and other formats are left to external converters.
4. **Small and readable.** A new feature is welcome if it fits in a few dozen clear lines; if it needs a large subsystem, it probably belongs in another package.

If you need more than this, Plots.jl and Makie.jl are excellent choices.

## Installation

```julia
] add Trazo
```

## Quick start

```julia
using Trazo

x = range(0, 2π; length = 200)
fig = plot(x, sin.(x); label = "sin", title = "Example", xlabel = "x", ylabel = "y")
plot!(fig, x, cos.(x); label = "cos", ls = :dash)
savefig(fig, "example.svg")
```

Functions return a `Figure`. The `!` variants and `savefig` take the figure as first argument; without it they act on the current figure, as in Plots.jl. `examples/demo.jl` builds about 35 example plots.

## Functions

| Function | What it does |
|---|---|
| `plot`, `plot!` | Lines; `plot()` creates an empty figure, `plot!(fig; kw...)` changes attributes |
| `scatter`, `scatter!` | Points |
| `bar`, `bar!` | Bars: numeric or categorical x, vertical or horizontal, grouped or stacked |
| `histogram`, `histogram!` | Histogram (`bins`, `normalize = true / :pdf / :probability`) |
| `heatmap`, `heatmap!` | Matrix as coloured cells (viridis, with colorbar) |
| `contour`, `contour!` | Level curves (`levels` = approximate number or vector of levels) |
| `boxplot`, `boxplot!` | Tukey boxplots (quartiles, 1.5 × IQR whiskers, outliers) |
| `violin`, `violin!` | Violins (Gaussian kernel density, with IQR and median) |
| `quiver`, `quiver!` | Vector field: `quiver(x, y; quiver = (u, v))` or `quiver(x, y, u, v)` |
| `polar`, `polar!` | Polar plot, same as `plot(θ, r; proj = :polar)` |
| `twinx(fig)` | Secondary y axis on the right; returns the twin figure |
| `plot(f1, f2, ...; layout)` | Subplots: figures arranged in a grid |
| `surface`, `wireframe` | 3D surfaces (coloured by height) and meshes |
| `plot(x, y, z)`, `scatter(x, y, z)` | 3D curves and points (also `plot3d`, `scatter3d`) |
| `hline!`, `vline!` | Horizontal and vertical reference lines |
| `annotate!` | Text at data coordinates |
| `title!`, `xlabel!`, `ylabel!`, `xlims!`, `ylims!`, `xticks!`, `yticks!` | Attribute setters |
| `savefig`, `svgstring`, `current` | Write SVG, get it as a `String`, current figure |

Call forms: `plot(y)`, `plot(x, y)`, `plot(x, Y)` with a matrix (one series per column), `plot(x, [y1, y2])`, `plot(f, a, b)`, `plot(f, xs)`, `plot([f, g], a, b)`, and `plot(points)` with a vector of `(x, y)` or `(x, y, z)` tuples.

## Attributes

**Series:** `label`, `color` (`c`, `lc`, `mc`, `seriescolor`), `lw` (`linewidth`, `w`), `ls` (`linestyle`: `:solid`, `:dash`, `:dot`, `:dashdot`, `:dashdotdot`, `:none`), `marker` (`m`, `markershape`: `:circle`, `:square`/`:rect`, `:diamond`, `:utriangle`, `:dtriangle`, `:hexagon`, `:star5`, `:x`/`:xcross`, `:cross`/`:+`), `ms` (`markersize`), `alpha`, `seriestype` (`:line`, `:scatter`, `:bar`, `:steppre`, `:steppost`, `:stepmid`), `group`.

Plots shorthands work too: `line = (2, :dash, :red)`, `marker = (:circle, 6, 0.5, :blue)`.

**Bands and error bars:** `fillrange`, `ribbon` (number, vector or `(lower, upper)`), `fillalpha`, `yerror`, `xerror`.

**Bars:** `bar_width`, `orientation = :horizontal`, and for a matrix `bar_position = :overlay | :dodge | :stack`.

**Figure:** `title`, `xlabel`, `ylabel`, `xlims`, `ylims`, `xticks`/`yticks` (positions, `(positions, labels)` or `false`), `xrotation`, `xscale`/`yscale` (`:identity`, `:log10`), `aspect_ratio = :equal`, `legend` (`:best`, `:topright`, `:topleft`, `:bottomright`, `:bottomleft`, `:outertopright`, `:outerright`, `false`), `grid`, `size`, `fontsize`, `colorbar`, `clims`.

**3D:** `zlabel`, `zlims`, `camera = (azimuth, elevation)` in degrees (default `(-60, 30)`).

## Coming from Plots.jl

Typical Plots code runs unchanged. Keywords Trazo does not support produce a warning (once per keyword) and are ignored, so a script never stops because of them.

Differences to know:

- Output is **SVG only**. Convert to PNG or PDF with `rsvg-convert` or Inkscape if needed; Typst and most current tools read SVG directly.
- One colour per series: `linecolor`, `markercolor` and `fillcolor` all set it.
- Only the **viridis** colormap is built in; other colormap names fall back to it.
- `layout` accepts `(rows, cols)` or a number of panels; there is no `@layout` macro, and a single `plot(...)` call cannot split series into panels.
- Not available yet: filled contours, `marker_z`/`zcolor`, date axes, LaTeX strings, `text(...)` objects in annotations, per-element font sizes, themes.
- Loading Trazo and Plots in the same session makes `plot`, `scatter`, etc. ambiguous; use `Trazo.plot` in that case.

## Limitations

- Text widths are estimated (no font metrics), so with unusual fonts a margin may be slightly off.
- 3D uses an orthographic camera and the painter's algorithm: curves and points are always drawn above surfaces.
- Very large heatmaps produce large SVG files (one rectangle per cell).

## About this package

Trazo was designed by Julio C. and written with Claude (Anthropic). Julio is not a professional programmer; he defined the scope, tested every version and reviewed the output. Bug reports and pull requests are welcome; please read the design principles above and [CONTRIBUTING.md](CONTRIBUTING.md) first.

## License

MIT
