"""
    Trazo

Lightweight 2D/3D plotting in pure Julia with direct SVG output.
Plots.jl-like API: `plot`, `scatter`, `bar`, `histogram`, `heatmap`, `contour`,
`surface`, `wireframe` and their in-place `!` variants.
"""
module Trazo

import Printf
using Statistics: mean, quantile, std

export plot, plot!, scatter, scatter!, bar, bar!, histogram, histogram!,
       heatmap, heatmap!, contour, contour!, surface, surface!, wireframe, wireframe!,
       hline!, vline!, annotate!, savefig, current, svgstring,
       boxplot, boxplot!, violin, violin!, quiver, quiver!, polar, polar!, twinx,
       plot3d, plot3d!, scatter3d, scatter3d!,
       title!, xlabel!, ylabel!, zlabel!, xlims!, ylims!, zlims!, xticks!, yticks!

include("types.jl")
include("ticks.jl")
include("text.jl")
include("colors.jl")
include("stats.jl")
include("hover.jl")
include("render.jl")
include("render3d.jl")
include("api.jl")

end # module
