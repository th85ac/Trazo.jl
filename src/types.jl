# Default colour cycle (Tableau 10)
const PALETTE = ["#1f77b4", "#ff7f0e", "#2ca02c", "#d62728", "#9467bd",
                 "#8c564b", "#e377c2", "#7f7f7f", "#bcbd22", "#17becf"]

const MARKERS = (:none, :circle, :square, :diamond, :utriangle, :dtriangle, :hexagon, :star5,
                 :x, :cross)
# Plots.jl marker names mapped to Trazo's
const MARKER_ALIASES = Dict(:rect => :square, :xcross => :x, :+ => :cross, :circ => :circle,
                            :star => :star5, :hex => :hexagon, :triangle => :utriangle,
                            :ltriangle => :utriangle, :rtriangle => :utriangle)
const LINESTYLES = (:solid, :dash, :dot, :dashdot, :dashdotdot, :none)
const LINESTYLE_ALIASES = Dict(:dashed => :dash, :dotted => :dot)
const LEGEND_CORNERS = (:topright, :topleft, :bottomright, :bottomleft)
const LEGEND_OUTER = (:outertopright, :outerright)
const LEGEND_POSITIONS = (:best, LEGEND_CORNERS..., LEGEND_OUTER..., :none)
const STEPS = (:none, :pre, :post, :mid)
const SCALES = (:identity, :log10)

# Series kinds whose data live on a grid (x, y vectors + z matrix)
const GRID_KINDS = (:surface, :wireframe, :heatmap, :contour)

mutable struct Series
    kind::Symbol            # :line, :scatter, :bar, :hline, :vline, :heatmap, :contour, :box,
                            # :violin, :quiver,
                            # :surface or :wireframe
    x::Vector{Float64}      # grid x values for grid kinds
    y::Vector{Float64}      # grid y values for grid kinds
    label::String
    color::String           # "" means automatic (palette, or colormap for grid kinds)
    lw::Float64
    ls::Symbol
    marker::Symbol
    ms::Float64
    alpha::Float64
    barwidth::Float64       # NaN means automatic
    z::Vector{Float64}      # 3D curves / points; empty for 2D series
    zmat::Matrix{Float64}   # grid kinds: size (length(y), length(x)); 0×0 otherwise
    steps::Symbol           # :none, :pre, :post or :mid (line series)
    horizontal::Bool        # bars along x, categories on the y axis
    base::Vector{Float64}   # bar bottoms (stacked bars); empty means 0
    bandlo::Vector{Float64} # lower edge of a filled band (fillrange / ribbon); empty = none
    bandhi::Vector{Float64} # upper edge of a filled band
    fillalpha::Float64      # NaN means automatic
    xerr::Vector{Float64}   # symmetric error bars; empty = none
    yerr::Vector{Float64}
    levels::Vector{Float64} # contour levels
    groups::Vector{Vector{Float64}}  # boxplot / violin: one data vector per group
    u::Vector{Float64}      # quiver: arrow components
    v::Vector{Float64}
    hover::Union{Nothing,Bool,Vector{String}}  # tooltips: as the figure, on/off, or text per point
end

# Series with default attributes
function Series(kind::Symbol, x::Vector{Float64}, y::Vector{Float64})
    isscatter = kind === :scatter
    return Series(kind, x, y, "", "", 1.5, :solid,
                  isscatter ? :circle : :none, isscatter ? 4.0 : 3.0, 1.0, NaN,
                  Float64[], zeros(0, 0), :none, false, Float64[], Float64[], Float64[],
                  NaN, Float64[], Float64[], Float64[],
                  Vector{Float64}[], Float64[], Float64[], nothing)
end

is3d(s::Series) = !isempty(s.z) || s.kind === :surface || s.kind === :wireframe

# Series coloured through the colormap (and therefore shown in the colorbar)
iscmapped(s::Series) = s.kind === :heatmap ||
                       ((s.kind === :contour || s.kind === :surface) && isempty(s.color))

struct Annotation
    x::Float64
    y::Float64
    text::String
    fontsize::Float64
    color::String
    halign::Symbol          # :left, :center or :right
end

mutable struct Figure
    series::Vector{Series}
    title::String
    xlabel::String
    ylabel::String
    xlims::Union{Nothing,NTuple{2,Float64}}
    ylims::Union{Nothing,NTuple{2,Float64}}
    xticklabels::Union{Nothing,Vector{String}}   # set for categorical x
    legend::Symbol
    grid::Bool
    width::Int
    height::Int
    fontsize::Float64
    zlabel::String
    zlims::Union{Nothing,NTuple{2,Float64}}
    camera::NTuple{2,Float64}                    # (azimuth, elevation) in degrees
    yticklabels::Union{Nothing,Vector{String}}   # set for categorical y (horizontal bars)
    xscale::Symbol                               # :identity or :log10
    yscale::Symbol
    colorbar::Symbol                             # :auto, :show or :none
    clims::Union{Nothing,NTuple{2,Float64}}      # colormap limits; nothing = data range
    annotations::Vector{Annotation}
    polar::Bool                                  # polar axes (x = angle in radians, y = radius)
    twin::Union{Nothing,Figure}                  # secondary y axis (see twinx)
    parent::Union{Nothing,Figure}                # set on a twin: the figure that owns it
    xticks::Union{Nothing,Tuple{Vector{Float64},Vector{String}}}  # user ticks; nothing = automatic
    yticks::Union{Nothing,Tuple{Vector{Float64},Vector{String}}}
    aspect::Float64                              # y/x pixels per data unit; NaN = free
    xrotation::Float64                           # x tick label rotation in degrees
    hover::Union{Nothing,Bool}                   # tooltips; nothing = session default (see hover.jl)
end

Figure() = Figure(Series[], "", "", "", nothing, nothing, nothing,
                  :best, true, 600, 400, 12.0, "", nothing, (-60.0, 30.0),
                  nothing, :identity, :identity, :auto, nothing, Annotation[],
                  false, nothing, nothing, nothing, nothing, NaN, 0.0, nothing)

Base.show(io::IO, fig::Figure) =
    print(io, "Trazo.Figure(", length(fig.series), " series, ",
          fig.width, "×", fig.height, ")")

# Several figures arranged in a grid (see plot(fig1, fig2, ...; layout))
mutable struct PlotGrid
    figs::Vector{Figure}
    rows::Int
    cols::Int
    width::Int
    height::Int
    title::String
    fontsize::Float64
end

Base.show(io::IO, g::PlotGrid) =
    print(io, "Trazo.PlotGrid(", length(g.figs), " figures, ", g.rows, "×", g.cols, ", ",
          g.width, "×", g.height, ")")
