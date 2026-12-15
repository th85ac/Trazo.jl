const CURRENT = Ref{Union{Figure,Nothing}}(nothing)

"""
    current()

Return the figure that `plot!`, `scatter!`, `bar!` and `savefig` act on by default.
"""
function current()
    CURRENT[] === nothing && error("Trazo: there is no current figure; call plot/scatter/bar first")
    return CURRENT[]::Figure
end

const FIGURE_KEYS = (:title, :xlabel, :ylabel, :zlabel, :xlims, :ylims, :zlims,
                     :legend, :grid, :size, :fontsize, :camera,
                     :xscale, :yscale, :colorbar, :clims, :proj,
                     :xticks, :yticks, :aspect_ratio, :xrotation, :xaxis, :yaxis)

# Plots.jl attribute names (and Trazo shorthands) mapped to Trazo's
const SERIES_ALIASES = Dict(
    :c => :color, :lc => :color, :linecolor => :color, :mc => :color, :markercolor => :color,
    :seriescolor => :color, :fc => :color, :fillcolor => :color, :colour => :color,
    :linewidth => :lw, :w => :lw, :width => :lw,
    :linestyle => :ls, :style => :ls,
    :m => :marker, :markershape => :marker, :shape => :marker,
    :markersize => :ms,
    :linealpha => :alpha, :la => :alpha, :markeralpha => :alpha, :ma => :alpha, :opacity => :alpha,
    :fa => :fillalpha,
    :lab => :label,
    :bar_width => :barwidth,
    :yerr => :yerror, :xerr => :xerror,
    :l => :line,
    :st => :seriestype, :t => :seriestype, :linetype => :seriestype)

const FIGURE_ALIASES = Dict(:xlim => :xlims, :ylim => :ylims, :zlim => :zlims,
                            :xtick => :xticks, :ytick => :yticks, :aspect => :aspect_ratio,
                            :ratio => :aspect_ratio, :xguide => :xlabel, :yguide => :ylabel,
                            :zguide => :zlabel, :colorbar_limits => :clims)

# Colormap names accepted as `color` for colormapped series (only viridis is built in)
const COLORMAP_NAMES = (:viridis, :plasma, :inferno, :magma, :cividis, :turbo, :jet, :heat,
                        :hot, :thermal, :grays, :greys, :blues, :reds, :RdBu, :coolwarm)

# Unsupported keywords are reported once each and ignored, so Plots code still runs
const WARNED = Set{Symbol}()
function warn_once(key::Symbol, msg::String)
    key in WARNED && return nothing
    push!(WARNED, key)
    @warn msg
    return nothing
end
warn_ignored(k::Symbol) = warn_once(k, "Trazo: keyword `$k` is not supported and was ignored")

# Canonical keyword names for a keyword collection
canonical(k::Symbol) = get(SERIES_ALIASES, k, get(FIGURE_ALIASES, k, k))
normkw(kw) = Dict{Symbol,Any}(canonical(k) => v for (k, v) in kw)

# Series keywords whose array values are data (one value per point), not one value per series
const DATA_KEYS = (:fillrange, :ribbon, :yerror, :xerror, :yerr, :xerr, :levels)

tofloat(v) = Float64[(a === missing || a === nothing) ? NaN : Float64(a) for a in v]

tolims(v) = (v === nothing || v === :auto) ? nothing : (Float64(v[1]), Float64(v[2]))

function toscale(v)
    sc = Symbol(v)
    sc = sc === :log ? :log10 : sc === :linear ? :identity : sc
    sc in SCALES || error("Trazo: unknown scale :$sc (use :identity or :log10)")
    return sc
end

# Scalar or per-point attribute expanded to n values
function per_point(v, n::Int, name::String)
    v isa Number && return fill(Float64(v), n)
    w = tofloat(v)
    length(w) == n || throw(DimensionMismatch("Trazo: `$name` has $(length(w)) values, expected $n"))
    return w
end

# Tick specification: a vector/range of positions, (positions, labels), or false/:none
function toticks(v)
    (v === nothing || v === :auto) && return nothing
    (v === false || v === :none || v === :hide) && return (Float64[], String[])
    if v isa Tuple && length(v) == 2
        pos = tofloat(v[1])
        labs = [string(a) for a in v[2]]
        length(pos) == length(labs) || throw(DimensionMismatch("Trazo: tick positions and labels differ in length"))
        return pos, labs
    end
    pos = tofloat(v)
    d = filter(>(0), diff(sort(pos)))
    return pos, ticklabels(pos, isempty(d) ? 1.0 : minimum(d))
end

const LEGEND_ALIASES = Dict(:right => :topright, :left => :topleft, :top => :topright,
                            :bottom => :bottomright, :inside => :best, :outertop => :outertopright,
                            :outerleft => :outerright, :outerbottom => :outerright,
                            :outertopleft => :outertopright, :outerbottomright => :outerright,
                            :outerbottomleft => :outerright)

function apply_figure_kw!(fig::Figure; kw...)
    for (k0, v) in kw
        k = get(FIGURE_ALIASES, k0, k0)
        if k === :title
            fig.title = string(v)
        elseif k === :xlabel
            fig.xlabel = string(v)
        elseif k === :ylabel
            fig.ylabel = string(v)
        elseif k === :xlims
            fig.xlims = tolims(v)
        elseif k === :ylims
            fig.ylims = tolims(v)
        elseif k === :legend
            pos = (v === false || v === nothing) ? :none : v === true ? :best : Symbol(v)
            pos = get(LEGEND_ALIASES, pos, pos)
            if !(pos in LEGEND_POSITIONS)
                @warn "Trazo: legend position :$pos is not supported; using :best"
                pos = :best
            end
            fig.legend = pos
        elseif k === :grid
            fig.grid = v isa Bool ? v : !(v === :none || v === nothing)
        elseif k === :size
            fig.width, fig.height = Int(v[1]), Int(v[2])
        elseif k === :fontsize
            fig.fontsize = Float64(v)
        elseif k === :zlabel
            fig.zlabel = string(v)
        elseif k === :zlims
            fig.zlims = tolims(v)
        elseif k === :camera
            fig.camera = (Float64(v[1]), Float64(v[2]))
        elseif k === :xscale || k === :xaxis && (v === :log || v === :log10)
            fig.xscale = toscale(v)
        elseif k === :yscale || k === :yaxis && (v === :log || v === :log10)
            fig.yscale = toscale(v)
        elseif k === :colorbar
            fig.colorbar = v === true ? :show : v === false ? :none : Symbol(v)
            fig.colorbar in (:auto, :show, :none) ||
                error("Trazo: colorbar must be true, false or :auto")
        elseif k === :clims
            fig.clims = tolims(v)
        elseif k === :xticks
            fig.xticks = toticks(v)
        elseif k === :yticks
            fig.yticks = toticks(v)
        elseif k === :aspect_ratio
            fig.aspect = (v === :equal || v === true) ? 1.0 : (v === :auto || v === :none || v === false) ? NaN : Float64(v)
        elseif k === :xrotation
            fig.xrotation = Float64(v)
        elseif k === :proj
            p = Symbol(v)
            p in (:polar, :none, :cartesian) || error("Trazo: proj must be :polar or :none")
            fig.polar = p === :polar
        end
    end
    return fig
end

# Plots "magic" tuples: line = (2, :dash, :red), marker = (:circle, 6, 0.5, :blue).
# Symbols that name a style/shape set it; a float in [0, 1] is the opacity; another number
# is the width/size; anything else is a colour.
function magic!(s::Series, v, isline::Bool)
    for a in (v isa Tuple ? v : (v,))
        sym = a isa Symbol ? a : nothing
        if sym !== nothing && isline && get(LINESTYLE_ALIASES, sym, sym) in LINESTYLES
            s.ls = get(LINESTYLE_ALIASES, sym, sym)
        elseif sym !== nothing && !isline && get(MARKER_ALIASES, sym, sym) in MARKERS
            s.marker = get(MARKER_ALIASES, sym, sym)
        elseif a isa AbstractFloat && 0 <= a <= 1
            s.alpha = Float64(a)
        elseif a isa Real
            isline ? (s.lw = Float64(a)) : (s.ms = Float64(a))
        else
            setcolor!(s, a)
        end
    end
    return s
end

function setcolor!(s::Series, v)
    if v === :auto || v === nothing
        s.color = ""
    elseif v isa Symbol && v in COLORMAP_NAMES
        v === :viridis || warn_once(v, "Trazo: only the viridis colormap is available; :$v was replaced by it")
        s.color = ""
    else
        s.color = string(v)
    end
    return s
end

function make_series(kind::Symbol, x, y; kw...)
    s = Series(kind, tofloat(x), tofloat(y))
    fillrange = nothing
    ribbon = nothing
    yerror = nothing
    xerror = nothing
    for (k0, v) in kw
        k = canonical(k0)
        k in FIGURE_KEYS && continue
        if k === :label
            s.label = (v === false || v === nothing || v === :none) ? "" : string(v)
        elseif k === :color
            setcolor!(s, v)
        elseif k === :lw
            s.lw = Float64(v)
        elseif k === :ls
            ls = get(LINESTYLE_ALIASES, Symbol(v), Symbol(v))
            ls in LINESTYLES || error("Trazo: unknown line style :$ls (use one of $(LINESTYLES))")
            s.ls = ls
        elseif k === :marker
            if v isa Tuple
                magic!(s, v, false)
            elseif v === false || v === nothing
                s.marker = :none
            else
                m = v === true ? :circle : get(MARKER_ALIASES, Symbol(v), Symbol(v))
                m in MARKERS || error("Trazo: unknown marker :$m (use one of $(MARKERS))")
                s.marker = m
            end
        elseif k === :line
            magic!(s, v, true)
        elseif k === :ms
            s.ms = Float64(v)
        elseif k === :alpha
            s.alpha = Float64(v)
        elseif k === :barwidth
            s.barwidth = Float64(v)
        elseif k === :steps
            s.steps = Symbol(v)
            s.steps in STEPS || error("Trazo: unknown steps :$(s.steps) (use one of $(STEPS))")
        elseif k === :orientation
            o = Symbol(v)
            o in (:v, :vertical, :h, :horizontal) ||
                error("Trazo: orientation must be :vertical or :horizontal")
            s.horizontal = o === :h || o === :horizontal
        elseif k === :fillrange
            fillrange = v
        elseif k === :ribbon
            ribbon = v
        elseif k === :fillalpha
            s.fillalpha = Float64(v)
        elseif k === :yerror
            yerror = v
        elseif k === :xerror
            xerror = v
        elseif k in (:levels, :bar_position, :seriestype, :group)
            # handled by contour / addseries!
        else
            warn_ignored(k0)
        end
    end
    # Grid series have independent x and y lengths
    if !(kind in GRID_KINDS) && !(kind === :hline || kind === :vline)
        length(s.x) == length(s.y) ||
            throw(DimensionMismatch("Trazo: x has $(length(s.x)) points but y has $(length(s.y))"))
    end
    n = length(s.y)
    if fillrange !== nothing
        s.bandlo = per_point(fillrange, n, "fillrange")
        s.bandhi = copy(s.y)
    end
    if ribbon !== nothing
        lo, hi = ribbon isa Tuple ? (per_point(ribbon[1], n, "ribbon"), per_point(ribbon[2], n, "ribbon")) :
                 (per_point(ribbon, n, "ribbon"), per_point(ribbon, n, "ribbon"))
        s.bandlo = s.y .- lo
        s.bandhi = s.y .+ hi
    end
    yerror === nothing || (s.yerr = per_point(yerror, n, "yerror"))
    xerror === nothing || (s.xerr = per_point(xerror, n, "xerror"))
    return s
end

function check_dims(fig::Figure, want3d::Bool)
    if !isempty(fig.series) && any(is3d, fig.series) != want3d
        error("Trazo: 2D and 3D series cannot be mixed in the same figure")
    end
    return nothing
end

# For matrix input, attributes given as arrays apply column by column: a row matrix
# (label = ["a" "b"]) or a vector gives one value per series; for data keywords
# (ribbon, yerror, ...) a matrix gives one column per series and a vector is shared.
function pick(k::Symbol, v, j::Int)
    if k in DATA_KEYS
        return v isa AbstractMatrix ? v[:, j] : v
    end
    return v isa AbstractArray ? v[j] : v
end

function set_categories!(fig::Figure, labels::Vector{String}, onY::Bool)
    current_labels = onY ? fig.yticklabels : fig.xticklabels
    if current_labels === nothing
        onY ? (fig.yticklabels = labels) : (fig.xticklabels = labels)
    elseif current_labels != labels
        error("Trazo: categorical values differ from those already in the figure")
    end
    return nothing
end

# seriestype (Plots) -> (kind, extra keywords)
function resolve_seriestype(kind::Symbol, st)
    st = Symbol(st)
    st in (:line, :path, :lines) && return :line, ()
    st === :scatter && return :scatter, ()
    st in (:bar, :bars) && return :bar, ()
    st === :steppre && return :line, (:steps => :pre,)
    st === :steppost && return :line, (:steps => :post,)
    st === :stepmid && return :line, (:steps => :mid,)
    st === :shape && return :line, ()
    st in (:hline, :vline) && return st, ()
    error("Trazo: seriestype :$st is not supported here (use :line, :scatter, :bar, :steppre, " *
          ":steppost or :stepmid, or the dedicated function, e.g. histogram)")
end

isvecvec(v) = v isa AbstractVector && !isempty(v) && all(a -> a isa AbstractVector, v)

function addseries!(fig::Figure, kind::Symbol, x, y; kw...)
    kwd = Dict{Symbol,Any}(kw)
    # seriestype / st / t / linetype changes the kind of series
    for k in collect(keys(kwd))
        if canonical(k) === :seriestype
            kind, extra = resolve_seriestype(kind, pop!(kwd, k))
            foreach(p -> (kwd[p[1]] = p[2]), extra)
        end
    end
    # plot!(v; seriestype = :hline) is hline!(v)
    if kind === :hline || kind === :vline
        return addlines!(fig, kind, y; kwd...)
    end
    # group = labels: one series per distinct value, labelled with it
    if haskey(kwd, :group)
        g = pop!(kwd, :group)
        xs, ys = x === nothing ? collect(1:length(y)) : collect(x), collect(y)
        for gv in unique(g)
            idx = findall(==(gv), g)
            kwg = copy(kwd)
            kwg[:label] = string(gv)
            addseries!(fig, kind, xs[idx], ys[idx]; kwg...)
        end
        return fig
    end
    # Vector of vectors: one series per element (x shared, per series, or 1:n)
    if isvecvec(y)
        for j in eachindex(y)
            xj = x === nothing ? (1:length(y[j])) : isvecvec(x) ? x[j] : x
            kwj = Dict{Symbol,Any}(k => (canonical(k) in FIGURE_KEYS ? v : pick(k, v, j)) for (k, v) in kwd)
            addseries!(fig, kind, xj, y[j]; kwj...)
        end
        return fig
    end
    x === nothing && (x = 1:size(y, 1))
    return addseries_core!(fig, kind, x, y; kwd...)
end

function addseries_core!(fig::Figure, kind::Symbol, x, y; kw...)
    check_dims(fig, false)
    horizontal = kind === :bar && Symbol(get(kw, :orientation, :v)) in (:h, :horizontal)
    if eltype(x) <: Union{AbstractString,Symbol,Char}
        labels = [string(a) for a in x]
        set_categories!(fig, labels, horizontal)
        x = 1:length(labels)
    end
    if y isa AbstractMatrix
        ncol = size(y, 2)
        pos = kind === :bar ? Symbol(get(kw, :bar_position, :overlay)) : :overlay
        pos in (:overlay, :dodge, :stack) ||
            error("Trazo: bar_position must be :overlay, :dodge or :stack")
        xs = tofloat(x)
        base = zeros(length(xs))
        each = 0.0
        if pos === :dodge
            ux = sort!(unique(filter(isfinite, xs)))
            spacing = length(ux) < 2 ? 1.0 : minimum(diff(ux))
            each = 0.8 * spacing / ncol
        end
        for j in 1:ncol
            kwj = Dict{Symbol,Any}(k => (canonical(k) in FIGURE_KEYS ? v : pick(k, v, j)) for (k, v) in kw)
            yj = tofloat(view(y, :, j))
            if pos === :dodge
                kwj[:barwidth] = each
                s = make_series(kind, xs .+ (j - (ncol + 1) / 2) * each, yj; kwj...)
            elseif pos === :stack
                yv = [isfinite(v) ? v : 0.0 for v in yj]      # missing values stack as 0
                s = make_series(kind, xs, base .+ yv; kwj...)
                s.base = copy(base)
                base = base .+ yv
            else
                s = make_series(kind, xs, yj; kwj...)
            end
            push!(fig.series, s)
        end
    else
        push!(fig.series, make_series(kind, x, y; kw...))
    end
    apply_figure_kw!(fig; kw...)
    CURRENT[] = fig
    return fig
end

# y given as a function (or vector of functions) of x; plot(f, xs) is also accepted
evalfun(y, x) = y
evalfun(fs::AbstractVector{<:Function}, x) = [evalfun(f, x) for f in fs]
# Points outside the domain of f (sqrt(-1), log(-1), ...) become gaps; a function that is
# undefined at every point still throws its DomainError
function evalfun(f::Function, x)
    undefined = 0
    y = map(x) do a
        try
            f(a)
        catch err
            err isa DomainError || rethrow()
            undefined += 1
            NaN
        end
    end
    return undefined > 0 && undefined == length(x) ? f.(x) : y
end
isfun(v) = v isa Function || v isa AbstractVector{<:Function}
fxy(x, y) = isfun(x) && !isfun(y) ? (y, evalfun(x, y)) : (x, evalfun(y, x))

# First of the candidate end points where f (or every function in f) can be evaluated
function first_valid(f, candidates)
    for x in candidates
        try
            f isa Function ? f(x) : foreach(g -> g(x), f)
            return x
        catch
        end
    end
    error("Trazo: cannot choose an interval for this function; give one, as in plot(f, a, b)")
end

# n x values for a function given without an interval: the x limits if they are set, else the
# x range of the data already in the figure, else -5 to 5 (as in Plots), reduced if f is not
# defined there. Spaced evenly along the axis, so logarithmically on a log axis.
function default_xs(fig::Figure, f, n::Integer)
    owner = fig.parent === nothing ? fig : fig.parent       # a twin shares the x axis
    tx, inv = tfun(owner.xscale), owner.xscale === :log10 ? exp10 : identity
    figs = [g for g in (owner, owner.twin) if g !== nothing && !isempty(g.series)]
    if owner.xlims !== nothing
        lo, hi = tx.(minmax(owner.xlims...))
    elseif !isempty(figs)
        foreach(g -> g.xscale = owner.xscale, figs)
        ranges = [data_limits(g)[1] for g in figs]
        lo, hi = minimum(first, ranges), maximum(last, ranges)
    else
        lo = tx(first_valid(f, inv.((-5.0, -1.0, 0.0, 0.01))))
        hi = tx(first_valid(f, inv.(filter(>(lo), (5.0, 1.0, 0.99, 0.0, -0.01)))))
    end
    return inv.(range(lo, hi; length = n))
end

# Generate plot/scatter/bar and their in-place variants with identical signatures
for (fn, kind) in ((:plot, :line), (:scatter, :scatter), (:bar, :bar))
    fn! = Symbol(fn, :!)
    k = QuoteNode(kind)
    @eval begin
        $fn(x, y; kw...) = $fn!(Figure(), x, y; kw...)
        $fn(y::AbstractVecOrMat; kw...) = $fn!(Figure(), y; kw...)
        $fn(f::Union{Function,AbstractVector{<:Function}}, a::Real, b::Real; kw...) =
            $fn!(Figure(), f, a, b; kw...)

        $fn!(fig::Figure, x, y; kw...) = addseries!(fig, $k, fxy(x, y)...; kw...)
        $fn!(fig::Figure, y::AbstractVecOrMat; kw...) = addseries!(fig, $k, nothing, y; kw...)
        # Functions over an interval: f or a vector of functions
        $fn!(fig::Figure, f::Union{Function,AbstractVector{<:Function}}, a::Real, b::Real;
             n::Integer = 200, kw...) =
            (xs = range(a, b; length = n); $fn!(fig, xs, f; kw...))

        $fn!(x, y; kw...) = $fn!(current(), x, y; kw...)
        $fn!(y::AbstractVecOrMat; kw...) = $fn!(current(), y; kw...)
        $fn!(f::Union{Function,AbstractVector{<:Function}}, a::Real, b::Real; kw...) =
            $fn!(current(), f, a, b; kw...)
    end
    # Functions without an interval: over the current x range (see default_xs)
    for F in (:Function, :(AbstractVector{<:Function}))
        @eval begin
            function $fn!(fig::Figure, f::$F; n::Integer = 200, kw...)
                apply_figure_kw!(fig; kw...)         # xlims and xscale decide the x values
                return $fn!(fig, default_xs(fig, f, n), f; kw...)
            end
            $fn!(f::$F; kw...) = $fn!(current(), f; kw...)
            $fn(f::$F; kw...) = $fn!(Figure(), f; kw...)
        end
    end
end

"""
    plot(; kw...)

Empty figure (made current), to be filled with `plot!`, `scatter!`, ... in a loop.
"""
function plot(; kw...)
    fig = Figure()
    plot!(fig; kw...)
    return fig
end

"""
    plot!(fig; kw...)
    plot!(; kw...)

Change figure attributes (`title`, `xlabel`, `xlims`, `legend`, ...) without adding data.
"""
function plot!(fig::Figure; kw...)
    for (k, _) in kw
        canonical(k) in FIGURE_KEYS || warn_ignored(k)
    end
    apply_figure_kw!(fig; kw...)
    CURRENT[] = fig
    return fig
end
plot!(; kw...) = plot!(current(); kw...)

# Attribute setters, as in Plots: title!("..."), xlims!(0, 1), xticks!(0:2), ...
for (fn, key) in ((:title!, :title), (:xlabel!, :xlabel), (:ylabel!, :ylabel), (:zlabel!, :zlabel),
                  (:xticks!, :xticks), (:yticks!, :yticks))
    k = QuoteNode(key)
    @eval begin
        $fn(fig::Figure, v) = plot!(fig; $k => v)
        $fn(v) = plot!(current(); $k => v)
    end
end
for (fn, key) in ((:xlims!, :xlims), (:ylims!, :ylims), (:zlims!, :zlims))
    k = QuoteNode(key)
    @eval begin
        $fn(fig::Figure, lo::Real, hi::Real) = plot!(fig; $k => (lo, hi))
        $fn(fig::Figure, v) = plot!(fig; $k => v)
        $fn(lo::Real, hi::Real) = plot!(current(); $k => (lo, hi))
        $fn(v) = plot!(current(); $k => v)
    end
end
# Tick setters also accept (positions, labels) as two arguments
xticks!(fig::Figure, pos::AbstractVector, labs::AbstractVector) = plot!(fig; xticks = (pos, labs))
xticks!(pos::AbstractVector, labs::AbstractVector) = xticks!(current(), pos, labs)
yticks!(fig::Figure, pos::AbstractVector, labs::AbstractVector) = plot!(fig; yticks = (pos, labs))
yticks!(pos::AbstractVector, labs::AbstractVector) = yticks!(current(), pos, labs)

# ---------------------------------------------------------------- reference lines, text

function addlines!(fig::Figure, kind::Symbol, v; kw...)
    check_dims(fig, false)
    vals = v isa Number ? [Float64(v)] : tofloat(v)
    nan = fill(NaN, length(vals))
    s = kind === :hline ? make_series(:hline, nan, vals; kw...) : make_series(:vline, vals, nan; kw...)
    push!(fig.series, s)
    apply_figure_kw!(fig; kw...)
    CURRENT[] = fig
    return fig
end

"""
    hline!(fig, y; kw...)
    hline!(y; kw...)

Add horizontal reference line(s) at `y` (a number or a vector) across the whole plot.
Line keywords: `label`, `color`, `lw`, `ls`, `alpha`.
"""
hline!(fig::Figure, y; kw...) = addlines!(fig, :hline, y; kw...)
hline!(y; kw...) = hline!(current(), y; kw...)

"""
    vline!(fig, x; kw...)
    vline!(x; kw...)

Add vertical reference line(s) at `x` (a number or a vector) across the whole plot.
"""
vline!(fig::Figure, x; kw...) = addlines!(fig, :vline, x; kw...)
vline!(x; kw...) = vline!(current(), x; kw...)

"""
    annotate!(fig, x, y, text; fontsize, color = "#222222", halign = :center)
    annotate!(x, y, text; kw...)

Write `text` at the data coordinates `(x, y)`. `halign` is `:left`, `:center` or `:right`.
"""
function annotate!(fig::Figure, x::Real, y::Real, text; fontsize::Real = fig.fontsize,
                   color = "#222222", halign::Symbol = :center)
    halign in (:left, :center, :right) || error("Trazo: halign must be :left, :center or :right")
    push!(fig.annotations, Annotation(Float64(x), Float64(y), string(text), Float64(fontsize),
                                      string(color), halign))
    CURRENT[] = fig
    return fig
end
annotate!(x::Real, y::Real, text; kw...) = annotate!(current(), x, y, text; kw...)
# Plots forms: annotate!((x, y, "text")), annotate!([(x1, y1, "a"), ...]), annotate!(xs, ys, texts)
annotate!(fig::Figure, t::Tuple; kw...) = annotate!(fig, t[1], t[2], t[3]; kw...)
function annotate!(fig::Figure, ts::AbstractVector{<:Tuple}; kw...)
    foreach(t -> annotate!(fig, t; kw...), ts)
    return fig
end
function annotate!(fig::Figure, xs::AbstractVector, ys::AbstractVector, texts::AbstractVector; kw...)
    foreach(i -> annotate!(fig, xs[i], ys[i], texts[i]; kw...), eachindex(xs, ys, texts))
    return fig
end
annotate!(t::Tuple; kw...) = annotate!(current(), t; kw...)
annotate!(ts::AbstractVector{<:Tuple}; kw...) = annotate!(current(), ts; kw...)
annotate!(xs::AbstractVector, ys::AbstractVector, texts::AbstractVector; kw...) =
    annotate!(current(), xs, ys, texts; kw...)

# ---------------------------------------------------------------- histogram

"""
    hist_counts(data, bins) -> (edges, counts)

`bins` is `:auto` (Sturges' rule with a round bin width), a number of bins
(rounded to a nice width) or a vector of bin edges. Bins are closed on the left,
the last one also on the right.
"""
function hist_counts(data, bins)
    v = filter(isfinite, tofloat(data))
    isempty(v) && error("Trazo: histogram needs at least one finite value")
    lo, hi = extrema(v)
    if bins isa AbstractVector
        edges = sort!(Float64.(collect(bins)))
    elseif hi == lo
        edges = [lo - 0.5, lo + 0.5]
    else
        nb = bins === :auto ? ceil(Int, log2(length(v))) + 1 : Int(bins)
        step = nicenum((hi - lo) / nb, true)
        k0 = floor(Int, lo / step + 1e-9)
        k1 = max(ceil(Int, hi / step - 1e-9), k0 + 1)
        edges = [k * step for k in k0:k1]
    end
    counts = zeros(length(edges) - 1)
    for a in v
        i = searchsortedlast(edges, a)
        (i == length(edges) && a == edges[end]) && (i -= 1)
        1 <= i <= length(counts) && (counts[i] += 1)
    end
    return edges, counts
end

"""
    histogram(data; bins = :auto, normalize = false, kw...)

Histogram of `data` drawn as bars. `bins` is `:auto`, a number of bins or a vector of
edges. `normalize = true` or `:pdf` gives a probability density (total area 1),
`:probability` the fraction of the data in each bin.
Accepts the bar keywords (`color`, `alpha`, `label`, `orientation`, ...).
"""
histogram(data; kw...) = histogram!(Figure(), data; kw...)

function histogram!(fig::Figure, data; bins = :auto, nbins = nothing, normalize = false, kw...)
    nbins === nothing || (bins = nbins)
    edges, counts = hist_counts(data, bins)
    mode = normalize === true ? :pdf : normalize === false ? :none : Symbol(normalize)
    if mode === :pdf || mode === :density
        counts = counts ./ (sum(counts) .* diff(edges))
    elseif mode === :probability
        counts = counts ./ sum(counts)
    elseif mode !== :none
        error("Trazo: normalize must be true/false, :pdf, :density, :probability or :none")
    end
    centers = (edges[1:(end - 1)] .+ edges[2:end]) ./ 2
    return addseries!(fig, :bar, centers, counts; barwidth = minimum(diff(edges)), kw...)
end
histogram!(data; kw...) = histogram!(current(), data; kw...)

# ---------------------------------------------------------------- heatmap, contour

function contour_levels(Z::Matrix{Float64}, levels)
    if levels isa Integer
        zf = filter(isfinite, vec(Z))
        isempty(zf) && return Float64[]
        lo, hi = extrema(zf)
        hi > lo || return Float64[]
        t, _ = niceticks(lo, hi; target = levels + 1)
        return [v for v in t if lo < v < hi]
    end
    return sort!(Float64.(collect(levels)))
end

# 2D grid series: z is a matrix of size (length(y), length(x)) or a function f(x, y)
function addgrid2!(fig::Figure, kind::Symbol, x, y, z; kw...)
    check_dims(fig, false)
    s = make_series(kind, x, y; kw...)
    if z isa Function
        z = [z(xi, yj) for yj in y, xi in x]
    end
    s.zmat = [(a === missing || a === nothing) ? NaN : Float64(a) for a in z]
    size(s.zmat) == (length(s.y), length(s.x)) ||
        throw(DimensionMismatch("Trazo: z must be a $(length(s.y))×$(length(s.x)) matrix " *
                                "(rows follow y, columns follow x), got $(size(s.zmat))"))
    if kind === :contour
        s.levels = contour_levels(s.zmat, get(kw, :levels, 10))
        any(k -> get(SERIES_ALIASES, k, k) === :lw, keys(kw)) || (s.lw = 1.2)
    end
    push!(fig.series, s)
    apply_figure_kw!(fig; kw...)
    CURRENT[] = fig
    return fig
end

for (fn, kind) in ((:heatmap, :heatmap), (:contour, :contour))
    fn! = Symbol(fn, :!)
    k = QuoteNode(kind)
    @eval begin
        $fn(x::AbstractVector, y::AbstractVector, z; kw...) = addgrid2!(Figure(), $k, x, y, z; kw...)
        $fn(z::AbstractMatrix; kw...) = $fn(1:size(z, 2), 1:size(z, 1), z; kw...)
        $fn!(fig::Figure, x::AbstractVector, y::AbstractVector, z; kw...) = addgrid2!(fig, $k, x, y, z; kw...)
        $fn!(x::AbstractVector, y::AbstractVector, z; kw...) = addgrid2!(current(), $k, x, y, z; kw...)
    end
end

@doc """
    heatmap(x, y, z; kw...)
    heatmap(x, y, f; kw...)
    heatmap(z; kw...)

Matrix `z` of size `(length(y), length(x))` (or a function `f(x, y)`) drawn as coloured
cells centred on the grid points (viridis colormap, with a colorbar).
Figure keywords: `clims = (lo, hi)`, `colorbar = true/false`.
""" heatmap
@doc "Add a heatmap to a figure (the current one by default)." heatmap!
@doc """
    contour(x, y, z; levels = 10, kw...)

Level curves of `z` (matrix of size `(length(y), length(x))` or function `f(x, y)`).
`levels` is an approximate number of round levels or a vector of levels.
Lines are coloured by level (viridis, with a colorbar) unless `color` is given.
""" contour
@doc "Add contour lines to a figure (the current one by default)." contour!

# ---------------------------------------------------------------- 3D series

# 3D curve or point cloud
function addcurve3!(fig::Figure, kind::Symbol, x, y, z; kw...)
    check_dims(fig, true)
    s = make_series(kind, x, y; kw...)
    s.z = tofloat(z)
    length(s.z) == length(s.x) ||
        throw(DimensionMismatch("Trazo: x has $(length(s.x)) points but z has $(length(s.z))"))
    push!(fig.series, s)
    apply_figure_kw!(fig; kw...)
    CURRENT[] = fig
    return fig
end

# Surface or wireframe over the grid x × y; z is a matrix or a function f(x, y)
function addgrid3!(fig::Figure, kind::Symbol, x, y, z; kw...)
    check_dims(fig, true)
    s = make_series(kind, x, y; kw...)
    if z isa Function
        z = [z(xi, yj) for yj in y, xi in x]
    end
    s.zmat = [(a === missing || a === nothing) ? NaN : Float64(a) for a in z]
    size(s.zmat) == (length(s.y), length(s.x)) ||
        throw(DimensionMismatch("Trazo: z must be a $(length(s.y))×$(length(s.x)) matrix " *
                                "(rows follow y, columns follow x), got $(size(s.zmat))"))
    if kind === :wireframe && !any(k -> get(SERIES_ALIASES, k, k) === :lw, keys(kw))
        s.lw = 0.8
    end
    push!(fig.series, s)
    apply_figure_kw!(fig; kw...)
    CURRENT[] = fig
    return fig
end

for (fn, kind) in ((:plot, :line), (:scatter, :scatter))
    fn! = Symbol(fn, :!)
    k = QuoteNode(kind)
    @eval begin
        $fn(x::AbstractVector, y::AbstractVector, z::AbstractVector; kw...) =
            addcurve3!(Figure(), $k, x, y, z; kw...)
        $fn!(fig::Figure, x::AbstractVector, y::AbstractVector, z::AbstractVector; kw...) =
            addcurve3!(fig, $k, x, y, z; kw...)
        $fn!(x::AbstractVector, y::AbstractVector, z::AbstractVector; kw...) =
            addcurve3!(current(), $k, x, y, z; kw...)
    end
end

# Plots names for 3D lines and points
plot3d(x, y, z; kw...) = plot(x, y, z; kw...)
plot3d!(args...; kw...) = plot!(args...; kw...)
scatter3d(x, y, z; kw...) = scatter(x, y, z; kw...)
scatter3d!(args...; kw...) = scatter!(args...; kw...)

for (fn, kind) in ((:surface, :surface), (:wireframe, :wireframe))
    fn! = Symbol(fn, :!)
    k = QuoteNode(kind)
    @eval begin
        $fn(x::AbstractVector, y::AbstractVector, z; kw...) = addgrid3!(Figure(), $k, x, y, z; kw...)
        $fn(z::AbstractMatrix; kw...) = $fn(1:size(z, 2), 1:size(z, 1), z; kw...)
        $fn!(fig::Figure, x::AbstractVector, y::AbstractVector, z; kw...) = addgrid3!(fig, $k, x, y, z; kw...)
        $fn!(x::AbstractVector, y::AbstractVector, z; kw...) = addgrid3!(current(), $k, x, y, z; kw...)
    end
end

@doc """
    surface(x, y, z; kw...)
    surface(x, y, f; kw...)
    surface(z; kw...)

Create a new 3D figure with a surface over the grid `x × y`. `z` is a matrix of size
`(length(y), length(x))` (rows follow y, columns follow x) or a function `f(x, y)`.
Coloured with the viridis colormap by height, unless `color` is given.

3D figure keywords (besides the 2D ones): `zlabel`, `zlims`,
`camera = (azimuth, elevation)` in degrees (default `(-60, 30)`).
""" surface
@doc "Add a surface to a 3D figure (the current one by default)." surface!
@doc """
    wireframe(x, y, z; kw...)

Like `surface`, but draws only the grid lines (no hidden-line removal).
""" wireframe
@doc "Add a wireframe to a 3D figure (the current one by default)." wireframe!

@doc """
    plot(y; kw...)
    plot(x, y; kw...)
    plot(f, a, b; n = 200, kw...)
    plot(x, y, z; kw...)

Create a new figure with a line series. `y` may be a matrix (one series per column).
With three vectors `x, y, z` the figure is 3D (see `surface` for the 3D keywords).

Series keywords: `label`, `color`/`c`, `lw`/`linewidth`, `ls`/`linestyle`
(`:solid`, `:dash`, `:dot`, `:dashdot`, `:none`), `marker`/`m`
(`:circle`, `:square`, `:diamond`, `:utriangle`, `:x`, `:cross`), `ms`/`markersize`, `alpha`,
`steps` (`:pre`, `:post`, `:mid`), `fillrange` (number or vector: fill between the line
and it), `ribbon` (number, vector or `(lower, upper)`: band around the line), `fillalpha`,
`yerror`/`yerr`, `xerror`/`xerr` (symmetric error bars).

Figure keywords: `title`, `xlabel`, `ylabel`, `xlims`, `ylims`,
`xscale`, `yscale` (`:identity` or `:log10`),
`legend` (`:best` (default, corner with least data underneath), `:topright`,
`:topleft`, `:bottomright`, `:bottomleft`, `:none`/`false`),
`grid`, `size = (w, h)`, `fontsize`, `colorbar`, `clims`.
""" plot

@doc "Add a line series to a figure (the current one by default). Same keywords as `plot`." plot!
@doc "Create a new figure with a scatter series. Same keywords as `plot`." scatter
@doc "Add a scatter series to a figure (the current one by default)." scatter!
@doc """
    bar(x, y; kw...)

Create a new figure with a bar series. `x` may be numbers or strings (categories).
Extra keywords: `barwidth` (default 0.8 × the minimum spacing between bars),
`orientation = :horizontal` (categories on the y axis), and for a matrix `y`
(one series per column) `bar_position = :overlay | :dodge | :stack`.
""" bar
@doc "Add a bar series to a figure (the current one by default)." bar!

# ---------------------------------------------------------------- boxplot, violin

# Data for boxplots and violins as one vector per group:
# a matrix (one group per column), a vector of vectors, or a single vector
function togroups(data)
    clean(v) = filter(isfinite, tofloat(v))
    if data isa AbstractMatrix
        return [clean(view(data, :, j)) for j in 1:size(data, 2)]
    elseif data isa AbstractVector && !isempty(data) && first(data) isa AbstractVector
        return [clean(g) for g in data]
    else
        return [clean(data)]
    end
end

function addgroups!(fig::Figure, kind::Symbol, x, data; kw...)
    check_dims(fig, false)
    groups = togroups(data)
    n = length(groups)
    if x === nothing
        # Continue after the groups already in the figure
        k0 = count(s -> s.kind === :box || s.kind === :violin, fig.series)
        x = (k0 + 1):(k0 + n)
    elseif eltype(x) <: Union{AbstractString,Symbol,Char}
        labels = [string(a) for a in x]
        length(labels) == n ||
            throw(DimensionMismatch("Trazo: $(length(labels)) labels for $n groups"))
        set_categories!(fig, labels, false)
        x = 1:n
    end
    xs = tofloat(x)
    length(xs) == n || throw(DimensionMismatch("Trazo: $(length(xs)) positions for $n groups"))
    # One series per group, so each group gets its own colour
    for j in 1:n
        kwj = Dict{Symbol,Any}(k => (k in FIGURE_KEYS ? v : pick(k, v, j)) for (k, v) in kw)
        s = make_series(kind, [xs[j]], [NaN]; kwj...)
        s.groups = [groups[j]]
        push!(fig.series, s)
    end
    apply_figure_kw!(fig; kw...)
    CURRENT[] = fig
    return fig
end

for (fn, kind) in ((:boxplot, :box), (:violin, :violin))
    fn! = Symbol(fn, :!)
    k = QuoteNode(kind)
    @eval begin
        $fn(data; kw...) = addgroups!(Figure(), $k, nothing, data; kw...)
        $fn(x, data; kw...) = addgroups!(Figure(), $k, x, data; kw...)
        $fn!(fig::Figure, data; kw...) = addgroups!(fig, $k, nothing, data; kw...)
        $fn!(fig::Figure, x, data; kw...) = addgroups!(fig, $k, x, data; kw...)
        $fn!(data; kw...) = addgroups!(current(), $k, nothing, data; kw...)
        $fn!(x, data; kw...) = addgroups!(current(), $k, x, data; kw...)
    end
end

@doc """
    boxplot(data; kw...)
    boxplot(x, data; kw...)

Tukey boxplots: box from the first to the third quartile, median line, whiskers to the
most extreme data within 1.5 × IQR, and the remaining points as outliers.
`data` is a matrix (one box per column), a vector of vectors or a single vector.
`x` gives the positions or category names (default 1, 2, …). Each box is a series with
its own colour; `label` and `color` may be vectors (one per box).
Extra keyword: `barwidth` (box width in x units, default 0.5).
""" boxplot
@doc "Add boxplots to a figure (the current one by default)." boxplot!
@doc """
    violin(data; kw...)
    violin(x, data; kw...)

Violin plots: Gaussian kernel density of each group (Silverman bandwidth) mirrored
around its position, with the interquartile range and the median inside.
Same data forms and keywords as `boxplot` (default width 0.8).
""" violin
@doc "Add violin plots to a figure (the current one by default)." violin!

# ---------------------------------------------------------------- quiver

function addquiver!(fig::Figure, x, y, u, v; kw...)
    check_dims(fig, false)
    s = make_series(:quiver, vec(collect(x)), vec(collect(y)); kw...)
    n = length(s.x)
    s.u = per_point(u isa AbstractArray ? vec(collect(u)) : u, n, "u")
    s.v = per_point(v isa AbstractArray ? vec(collect(v)) : v, n, "v")
    s.lw = any(k -> get(SERIES_ALIASES, k, k) === :lw, keys(kw)) ? s.lw : 1.2
    push!(fig.series, s)
    apply_figure_kw!(fig; kw...)
    CURRENT[] = fig
    return fig
end

function split_quiver(kw)
    haskey(kw, :quiver) || error("Trazo: quiver needs `quiver = (u, v)` or the form quiver(x, y, u, v)")
    q = kw[:quiver]
    rest = (k => v for (k, v) in kw if k !== :quiver)
    return q[1], q[2], rest
end

quiver(x, y, u, v; kw...) = addquiver!(Figure(), x, y, u, v; kw...)
quiver!(fig::Figure, x, y, u, v; kw...) = addquiver!(fig, x, y, u, v; kw...)
quiver!(x, y, u, v; kw...) = addquiver!(current(), x, y, u, v; kw...)
function quiver(x, y; kw...)
    u, v, rest = split_quiver(kw)
    return addquiver!(Figure(), x, y, u, v; rest...)
end
function quiver!(fig::Figure, x, y; kw...)
    u, v, rest = split_quiver(kw)
    return addquiver!(fig, x, y, u, v; rest...)
end
quiver!(x, y; kw...) = quiver!(current(), x, y; kw...)

@doc """
    quiver(x, y; quiver = (u, v), kw...)
    quiver(x, y, u, v; kw...)

Vector field: an arrow from each point `(x[i], y[i])` to `(x[i] + u[i], y[i] + v[i])`,
in data units. `x, y, u, v` may be vectors or matrices of the same size (they are
flattened); `u` and `v` may also be numbers. Scale `u, v` yourself to adjust the length.
""" quiver
@doc "Add a vector field to a figure (the current one by default)." quiver!

# ---------------------------------------------------------------- polar

"""
    polar(θ, r; kw...)

Line plot in polar axes: `θ` in radians (counter-clockwise from the right), `r ≥ 0`.
Same keywords as `plot` (`marker` for points); `ylims = (0, rmax)` fixes the radius.
Equivalent to `plot(θ, r; proj = :polar)`. The legend goes outside by default.
"""
polar(θ, r; kw...) = plot(θ, r; proj = :polar, kw...)
polar!(fig::Figure, θ, r; kw...) = plot!(fig, θ, r; kw...)
polar!(θ, r; kw...) = plot!(current(), θ, r; kw...)

# ---------------------------------------------------------------- twin axis

"""
    twinx(fig = current()) -> Figure

Secondary y axis on the right of `fig`, sharing its x axis. Returns the twin figure and
makes it current, so `plot!` adds series against the new axis:

```julia
fig = plot(t, temp; ylabel = "Temperature")
ax2 = twinx(fig)
plot!(ax2, t, rain; ylabel = "Rain", color = "#1f77b4")
savefig(fig, "twin.svg")   # saving ax2 gives the same file
```

The twin takes `ylabel`, `ylims` and `yscale`; the legend combines both axes.
"""
function twinx(fig::Figure = current())
    fig.parent === nothing || error("Trazo: a twin axis cannot have its own twin")
    if fig.twin === nothing
        tw = Figure()
        tw.parent = fig
        tw.legend = :none
        fig.twin = tw
    end
    CURRENT[] = fig.twin
    return fig.twin
end

# ---------------------------------------------------------------- subplots

function make_grid(figs::Vector{Figure}; layout = nothing, size = nothing, title = "",
                   fontsize = nothing)
    n = length(figs)
    figs = [f.parent === nothing ? f : f.parent for f in figs]
    if layout === nothing
        cols = ceil(Int, sqrt(n))
        rows = ceil(Int, n / cols)
    elseif layout isa Integer
        # As in Plots: the number of panels, arranged as squarely as possible
        cols = ceil(Int, sqrt(layout))
        rows = ceil(Int, layout / cols)
    else
        rows, cols = Int(layout[1]), Int(layout[2])
    end
    rows * cols >= n || error("Trazo: layout $rows×$cols has room for $(rows * cols) plots, got $n")
    W, H = size === nothing ? (450 * cols, 320 * rows + (isempty(title) ? 0 : 40)) :
           (Int(size[1]), Int(size[2]))
    fs = fontsize === nothing ? figs[1].fontsize : Float64(fontsize)
    return PlotGrid(figs, rows, cols, W, H, string(title), fs)
end

"""
    plot(fig1, fig2, ...; layout = nothing, size = nothing, title = "")

Arrange existing figures in a grid. `layout` is `(rows, cols)` or a number of panels
(default: as square as possible, filled row by row). Each figure keeps its own
settings but is drawn in its cell; the default size is 450 × 320 per cell.
Returns a `PlotGrid`, which `savefig`, `svgstring` and inline display accept.
"""
plot(f1::Figure, f2::Figure; kw...) = make_grid([f1, f2]; kw...)
plot(f1::Figure, f2::Figure, f3::Figure, fs::Figure...; kw...) = make_grid([f1, f2, f3, fs...]; kw...)
plot(figs::AbstractVector{Figure}; kw...) = make_grid(collect(figs); kw...)

"""
    svgstring(fig = current()) -> String

Return the SVG document for `fig` as a string.
"""
svgstring(fig::Union{Figure,PlotGrid} = current()) = sprint(render, fig)

"""
    savefig(fig, path)
    savefig(path)

Write the figure (the current one by default) to an `.svg` file.
"""
function savefig(fig::Union{Figure,PlotGrid}, path::AbstractString)
    endswith(lowercase(path), ".svg") ||
        error("Trazo: only .svg output is supported (convert to PNG/PDF with e.g. rsvg-convert or Inkscape)")
    open(io -> render(io, fig), path, "w")
    return path
end
savefig(path::AbstractString) = savefig(current(), path)

# Inline display in VS Code, Pluto, Jupyter, etc.
Base.show(io::IO, ::MIME"image/svg+xml", fig::Union{Figure,PlotGrid}) = render(io, fig)
