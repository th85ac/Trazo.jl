# Counter used to give each SVG a unique clip-path / gradient id (several plots
# inlined in the same notebook page share one id namespace).
const SVG_ID = Ref(0)

# ---------------------------------------------------------------- helpers

# Width of boxes and violins in x units
groupwidth(s::Series) = isnan(s.barwidth) ? (s.kind === :box ? 0.5 : 0.8) : s.barwidth

function barwidth(s::Series)
    isnan(s.barwidth) || return s.barwidth
    xs = sort!(unique(filter(isfinite, s.x)))
    length(xs) < 2 && return 0.8
    return 0.8 * minimum(diff(xs))
end

# Axis transform for a scale: data value -> axis coordinate (NaN if not representable)
tfun(scale::Symbol) = scale === :log10 ? (v -> v > 0 ? log10(v) : NaN) : identity

# Cell edges around grid centres (heatmap cells)
function cell_edges(v::Vector{Float64})
    n = length(v)
    n == 1 && return [v[1] - 0.5, v[1] + 0.5]
    e = Vector{Float64}(undef, n + 1)
    for i in 2:n
        e[i] = (v[i - 1] + v[i]) / 2
    end
    e[1] = v[1] - (e[2] - v[1])
    e[n + 1] = v[n] + (v[n] - e[n])
    return e
end

# Data ranges in axis coordinates (after the scale transform).
# Also reports whether bars anchor an axis at zero and whether the plot must be tight
# (heatmaps and contours fill the axes without padding).
function data_limits(fig::Figure)
    tx, ty = tfun(fig.xscale), tfun(fig.yscale)
    xs = Float64[]
    ys = Float64[]
    pushx!(v) = push!(xs, tx(v))
    pushy!(v) = push!(ys, ty(v))
    anchor_x = false
    anchor_y = false
    tight = false
    for s in fig.series
        k = s.kind
        if k === :bar
            w = barwidth(s)
            for i in eachindex(s.x)
                p, v = s.x[i], s.y[i]
                b = isempty(s.base) ? 0.0 : s.base[i]
                if s.horizontal
                    pushy!(p - w / 2); pushy!(p + w / 2); pushx!(v); pushx!(b)
                else
                    pushx!(p - w / 2); pushx!(p + w / 2); pushy!(v); pushy!(b)
                end
            end
            if s.horizontal
                anchor_x = true
            else
                anchor_y = true
            end
        elseif k === :hline
            foreach(pushy!, s.y)
        elseif k === :vline
            foreach(pushx!, s.x)
        elseif k === :heatmap
            ex, ey = cell_edges(s.x), cell_edges(s.y)
            pushx!(first(ex)); pushx!(last(ex)); pushy!(first(ey)); pushy!(last(ey))
            tight = true
        elseif k === :contour
            foreach(pushx!, s.x)
            foreach(pushy!, s.y)
            tight = true
        elseif k === :box || k === :violin
            w = groupwidth(s)
            for (i, g) in enumerate(s.groups)
                isempty(g) && continue
                pushx!(s.x[i] - w / 2); pushx!(s.x[i] + w / 2)
                foreach(pushy!, g)
            end
        elseif k === :quiver
            for i in eachindex(s.x)
                pushx!(s.x[i]); pushx!(s.x[i] + s.u[i])
                pushy!(s.y[i]); pushy!(s.y[i] + s.v[i])
            end
        else
            foreach(pushx!, s.x)
            foreach(pushy!, s.y)
            foreach(pushy!, s.bandlo)
            foreach(pushy!, s.bandhi)
        end
        # Error bars (on bars with horizontal orientation the value axis is x)
        if k === :line || k === :scatter || k === :bar
            vals = (k === :bar && s.horizontal) ? s.y : s.x
            for i in eachindex(s.xerr)
                pushx!(vals[i] - s.xerr[i]); pushx!(vals[i] + s.xerr[i])
            end
            if !(k === :bar && s.horizontal)
                for i in eachindex(s.yerr)
                    pushy!(s.y[i] - s.yerr[i]); pushy!(s.y[i] + s.yerr[i])
                end
            end
        end
    end
    filter!(isfinite, xs)
    filter!(isfinite, ys)
    xr = isempty(xs) ? (0.0, 1.0) : extrema(xs)
    yr = isempty(ys) ? (0.0, 1.0) : extrema(ys)
    return xr, yr, anchor_x, anchor_y, tight
end

# Add a margin around the data range; bars keep their baseline at zero.
function padded(r::NTuple{2,Float64}, frac::Float64, anchor0::Bool)
    lo, hi = r
    if !(hi > lo)
        d = lo == 0 ? 1.0 : 0.1 * abs(lo)
        return (lo - d, hi + d)
    end
    d = frac * (hi - lo)
    lo2 = (anchor0 && lo == 0) ? lo : lo - d
    hi2 = (anchor0 && hi == 0) ? hi : hi + d
    return (lo2, hi2)
end

# Axis limits in axis coordinates
function axis_limits(fig::Figure)
    xr, yr, ax0, ay0, tight = data_limits(fig)
    # A secondary y axis (twinx) shares the x axis
    if fig.twin !== nothing && !isempty(fig.twin.series)
        tw = fig.twin
        tw.xscale = fig.xscale
        xr2, _, ax2, _, tight2 = data_limits(tw)
        xr = isempty(fig.series) ? xr2 : (min(xr[1], xr2[1]), max(xr[2], xr2[2]))
        ax0 |= ax2
        tight |= tight2
    end
    tx, ty = tfun(fig.xscale), tfun(fig.yscale)
    xl = fig.xlims === nothing ? padded(xr, tight ? 0.0 : 0.02, ax0) :
         (tx(fig.xlims[1]), tx(fig.xlims[2]))
    yl = fig.ylims === nothing ? padded(yr, tight ? 0.0 : 0.05, ay0) :
         (ty(fig.ylims[1]), ty(fig.ylims[2]))
    if fig.xticklabels !== nothing && fig.xlims === nothing
        n = length(fig.xticklabels)
        xl = (min(xl[1], 0.5), max(xl[2], n + 0.5))
    end
    if fig.yticklabels !== nothing && fig.ylims === nothing
        n = length(fig.yticklabels)
        yl = (min(yl[1], 0.5), max(yl[2], n + 0.5))
    end
    all(isfinite, (xl..., yl...)) ||
        error("Trazo: axis limits are not finite (non-positive limits on a log axis?)")
    return xl, yl
end

# User ticks (data positions and labels) mapped to axis coordinates, keeping those in range
function user_ticks(t, tf, lo, hi)
    pos, labs = t
    keep = [i for i in eachindex(pos) if isfinite(tf(pos[i])) && lo - 1e-9 * (hi - lo) <= tf(pos[i]) <= hi + 1e-9 * (hi - lo)]
    return [tf(pos[i]) for i in keep], labs[keep]
end

# y limits of a secondary axis, in its own axis coordinates
function twin_ylimits(tw::Figure)
    _, yr, _, ay0, tight = data_limits(tw)
    ty = tfun(tw.yscale)
    yl = tw.ylims === nothing ? padded(yr, tight ? 0.0 : 0.05, ay0) : (ty(tw.ylims[1]), ty(tw.ylims[2]))
    all(isfinite, yl) || error("Trazo: secondary axis limits are not finite")
    return yl
end

const SUPERSCRIPTS = Dict('0' => '⁰', '1' => '¹', '2' => '²', '3' => '³', '4' => '⁴',
                          '5' => '⁵', '6' => '⁶', '7' => '⁷', '8' => '⁸', '9' => '⁹',
                          '-' => '⁻')
superscript(n::Integer) = map(c -> SUPERSCRIPTS[c], string(n))

# Ticks on a log10 axis; lo and hi are exponents. Returns positions (exponents) and labels.
function logticks(lo::Float64, hi::Float64)
    kmin, kmax = ceil(Int, lo - 1e-9), floor(Int, hi + 1e-9)
    if kmax - kmin >= 2
        # Powers of ten, thinned out when there are many decades
        stepk = max(1, ceil(Int, (kmax - kmin + 1) / 8))
        ks = kmin:stepk:kmax
        return Float64.(collect(ks)), ["10" * superscript(k) for k in ks]
    end
    # Narrow range: 1, 2, 5 × 10^k
    ts = Float64[]
    ls = String[]
    fmt = Printf.Format("%.10g")
    for k in (floor(Int, lo) - 1):(ceil(Int, hi) + 1), m in (1, 2, 5)
        t = log10(m) + k
        if lo - 1e-9 <= t <= hi + 1e-9
            push!(ts, t)
            push!(ls, replace(Printf.format(fmt, m * 10.0^k), "-" => "−"))
        end
    end
    return ts, ls
end

function axis_ticks(lo::Float64, hi::Float64, scale::Symbol, target::Int)
    scale === :log10 && return logticks(lo, hi)
    t, st = niceticks(lo, hi; target = target)
    return t, ticklabels(t, st)
end

# Visible polylines in pixel coordinates, split where a point cannot be drawn
function pixel_segments(x::Vector{Float64}, y::Vector{Float64}, sx, sy)
    segs = Vector{Vector{NTuple{2,Float64}}}()
    cur = NTuple{2,Float64}[]
    for (a, b) in zip(x, y)
        X, Y = sx(a), sy(b)
        if isfinite(X) && isfinite(Y)
            push!(cur, (X, Y))
        elseif !isempty(cur)
            push!(segs, cur)
            cur = NTuple{2,Float64}[]
        end
    end
    isempty(cur) || push!(segs, cur)
    return segs
end

# Insert the corner points of a step line (monotone transforms keep steps intact,
# so this can be done in pixel space)
function stepped(p::Vector{NTuple{2,Float64}}, mode::Symbol)
    (mode === :none || length(p) < 2) && return p
    q = NTuple{2,Float64}[p[1]]
    for i in 2:length(p)
        (x0, y0), (x1, y1) = p[i - 1], p[i]
        if mode === :post
            push!(q, (x1, y0))
        elseif mode === :pre
            push!(q, (x0, y1))
        else
            xm = (x0 + x1) / 2
            push!(q, (xm, y0))
            push!(q, (xm, y1))
        end
        push!(q, (x1, y1))
    end
    return q
end

pts_attr(p) = join(("$(f2(a[1])),$(f2(a[2]))" for a in p), " ")

function dasharray(ls::Symbol, lw::Float64)
    (ls === :solid || ls === :none) && return ""
    u = 1.5 * max(lw, 1.0)
    pat = ls === :dash ? (4, 3) : ls === :dot ? (1, 2) :
          ls === :dashdot ? (4, 2, 1, 2) : (4, 2, 1, 2, 1, 2)
    return " stroke-dasharray=\"" * join((f2(p * u) for p in pat), ",") * "\""
end

stroke_attrs(s::Series, c::String) =
    "stroke=\"$c\" stroke-width=\"$(f2(s.lw))\"" * dasharray(s.ls, s.lw) *
    " stroke-opacity=\"$(f2(s.alpha))\""

polygon(io::IO, pts) = print(io, "<polygon points=\"", pts_attr(pts), "\"/>")

function draw_marker(io::IO, m::Symbol, X::Float64, Y::Float64, r::Float64)
    if m === :circle
        print(io, "<circle cx=\"$(f2(X))\" cy=\"$(f2(Y))\" r=\"$(f2(r))\"/>")
    elseif m === :square
        print(io, "<rect x=\"$(f2(X - r))\" y=\"$(f2(Y - r))\" width=\"$(f2(2r))\" height=\"$(f2(2r))\"/>")
    elseif m === :diamond
        polygon(io, ((X, Y - 1.3r), (X + 1.3r, Y), (X, Y + 1.3r), (X - 1.3r, Y)))
    elseif m === :utriangle
        polygon(io, ((X, Y - 1.3r), (X + 1.15r, Y + 0.7r), (X - 1.15r, Y + 0.7r)))
    elseif m === :dtriangle
        polygon(io, ((X, Y + 1.3r), (X + 1.15r, Y - 0.7r), (X - 1.15r, Y - 0.7r)))
    elseif m === :hexagon
        polygon(io, [(X + 1.1r * cos(a), Y + 1.1r * sin(a)) for a in (0:5) .* (π / 3)])
    elseif m === :star5
        polygon(io, [(X + ρ * sin(a), Y - ρ * cos(a))
                     for (k, a) in enumerate((0:9) .* (π / 5)) for ρ in (isodd(k) ? 1.45r : 0.6r)])
    elseif m === :x
        print(io, "<path d=\"M$(f2(X - r)),$(f2(Y - r))L$(f2(X + r)),$(f2(Y + r))",
              "M$(f2(X - r)),$(f2(Y + r))L$(f2(X + r)),$(f2(Y - r))\" fill=\"none\" stroke-width=\"1.5\"/>")
    elseif m === :cross
        print(io, "<path d=\"M$(f2(X - r)),$(f2(Y))L$(f2(X + r)),$(f2(Y))",
              "M$(f2(X)),$(f2(Y - r))L$(f2(X)),$(f2(Y + r))\" fill=\"none\" stroke-width=\"1.5\"/>")
    end
    return nothing
end

marker_group_open(io::IO, c::String, alpha::Float64) =
    print(io, "<g fill=\"$c\" fill-opacity=\"$(f2(alpha))\" stroke=\"$c\" stroke-opacity=\"$(f2(alpha))\" stroke-width=\"0\">")

# ---------------------------------------------------------------- series drawing
# box = (px0, px1, py0, py1): plot area in pixels; clims: colormap limits

# Pixel rectangle (x0, x1, y0, y1) of bar i, or nothing if it cannot be drawn
function bar_rect(s::Series, i::Int, sx, sy, box, w::Float64 = barwidth(s))
    px0, px1, py0, py1 = box
    p, v = s.x[i], s.y[i]
    (isfinite(p) && isfinite(v)) || return nothing
    b = isempty(s.base) ? 0.0 : s.base[i]
    if s.horizontal
        Xv, Xb = sx(v), sx(b)
        isfinite(Xb) || (Xb = px0 - 1)              # zero baseline on a log axis
        isfinite(Xv) || return nothing
        return (minmax(Xv, Xb)..., minmax(sy(p + w / 2), sy(p - w / 2))...)
    end
    Yv, Yb = sy(v), sy(b)
    isfinite(Yb) || (Yb = py1 + 1)
    isfinite(Yv) || return nothing
    return (minmax(sx(p - w / 2), sx(p + w / 2))..., minmax(Yv, Yb)...)
end

function draw_bars(io::IO, s::Series, c::String, sx, sy, box)
    w = barwidth(s)
    print(io, "<g fill=\"$c\" fill-opacity=\"$(f2(s.alpha))\" stroke=\"white\" stroke-width=\"0.5\">")
    for i in eachindex(s.x)
        r = bar_rect(s, i, sx, sy, box, w)
        r === nothing && continue
        xa, xc, ya, yc = r
        print(io, "<rect x=\"$(f2(xa))\" y=\"$(f2(ya))\" width=\"$(f2(xc - xa))\" height=\"$(f2(yc - ya))\"/>")
    end
    println(io, "</g>")
    return nothing
end

# Filled band between bandlo and bandhi (fillrange / ribbon)
function draw_band(io::IO, s::Series, c::String, sx, sy)
    fa = isnan(s.fillalpha) ? 0.3 : s.fillalpha
    hi = NTuple{2,Float64}[]
    lo = NTuple{2,Float64}[]
    function emit()
        if length(hi) >= 2
            pts = vcat(stepped(hi, s.steps), reverse(stepped(lo, s.steps)))
            println(io, "<polygon points=\"", pts_attr(pts), "\" fill=\"$c\" fill-opacity=\"$(f2(fa))\" stroke=\"none\"/>")
        end
        empty!(hi)
        empty!(lo)
    end
    for i in eachindex(s.x)
        X, Yh, Yl = sx(s.x[i]), sy(s.bandhi[i]), sy(s.bandlo[i])
        if isfinite(X) && isfinite(Yh) && isfinite(Yl)
            push!(hi, (X, Yh))
            push!(lo, (X, Yl))
        else
            emit()
        end
    end
    emit()
    return nothing
end

function draw_errorbars(io::IO, s::Series, c::String, sx, sy, box)
    (isempty(s.yerr) && isempty(s.xerr)) && return nothing
    px0, px1, py0, py1 = box
    cap = 3.0
    print(io, "<g stroke=\"$c\" stroke-width=\"1\" stroke-opacity=\"$(f2(s.alpha))\">")
    for i in eachindex(s.x)
        # On horizontal bars the value is plotted along x
        xv, yv = s.horizontal ? (s.y[i], s.x[i]) : (s.x[i], s.y[i])
        X, Y = sx(xv), sy(yv)
        (isfinite(X) && isfinite(Y)) || continue
        if !isempty(s.yerr) && !s.horizontal && isfinite(s.yerr[i])
            Y1, Y2 = sy(yv - s.yerr[i]), sy(yv + s.yerr[i])
            isfinite(Y1) || (Y1 = py1)
            isfinite(Y2) || continue
            print(io, "<line x1=\"$(f2(X))\" y1=\"$(f2(Y1))\" x2=\"$(f2(X))\" y2=\"$(f2(Y2))\"/>",
                  "<line x1=\"$(f2(X - cap))\" y1=\"$(f2(Y1))\" x2=\"$(f2(X + cap))\" y2=\"$(f2(Y1))\"/>",
                  "<line x1=\"$(f2(X - cap))\" y1=\"$(f2(Y2))\" x2=\"$(f2(X + cap))\" y2=\"$(f2(Y2))\"/>")
        end
        if !isempty(s.xerr) && isfinite(s.xerr[i])
            X1, X2 = sx(xv - s.xerr[i]), sx(xv + s.xerr[i])
            isfinite(X1) || (X1 = px0)
            isfinite(X2) || continue
            print(io, "<line x1=\"$(f2(X1))\" y1=\"$(f2(Y))\" x2=\"$(f2(X2))\" y2=\"$(f2(Y))\"/>",
                  "<line x1=\"$(f2(X1))\" y1=\"$(f2(Y - cap))\" x2=\"$(f2(X1))\" y2=\"$(f2(Y + cap))\"/>",
                  "<line x1=\"$(f2(X2))\" y1=\"$(f2(Y - cap))\" x2=\"$(f2(X2))\" y2=\"$(f2(Y + cap))\"/>")
        end
    end
    println(io, "</g>")
    return nothing
end

function draw_heatmap(io::IO, s::Series, sx, sy, clims)
    lo, hi = clims
    span = hi > lo ? hi - lo : 1.0
    ex, ey = cell_edges(s.x), cell_edges(s.y)
    Z = s.zmat
    opaque = s.alpha >= 1
    op = opaque ? "" : " fill-opacity=\"$(f2(s.alpha))\""
    print(io, "<g$op>")
    for j in axes(Z, 1), i in axes(Z, 2)
        z = Z[j, i]
        isfinite(z) || continue
        X1, X2 = sx(ex[i]), sx(ex[i + 1])
        Y1, Y2 = sy(ey[j]), sy(ey[j + 1])
        all(isfinite, (X1, X2, Y1, Y2)) || continue
        xa, xb = minmax(X1, X2)
        ya, yb = minmax(Y1, Y2)
        col = colormap((z - lo) / span)
        # A thin outline in the cell colour hides antialiasing seams between
        # neighbouring cells (skipped when transparent, it would show as a darker edge)
        edge = opaque ? " stroke=\"$col\" stroke-width=\"0.6\"" : ""
        print(io, "<rect x=\"$(f2(xa))\" y=\"$(f2(ya))\" width=\"$(f2(xb - xa))\" ",
              "height=\"$(f2(yb - ya))\" fill=\"$col\"$edge/>")
    end
    println(io, "</g>")
    return nothing
end

"""
    contour_segments(x, y, Z, c) -> Vector{NTuple{4,Float64}}

Marching squares: line segments `(x1, y1, x2, y2)` of the level curve `Z = c`.
`Z` has size `(length(y), length(x))`. Saddle cells are resolved with the cell average.
"""
function contour_segments(x::Vector{Float64}, y::Vector{Float64}, Z::Matrix{Float64}, c::Float64)
    segs = NTuple{4,Float64}[]
    E = NTuple{2,Float64}[]
    for j in 1:(size(Z, 1) - 1), i in 1:(size(Z, 2) - 1)
        z00, z10, z11, z01 = Z[j, i], Z[j, i + 1], Z[j + 1, i + 1], Z[j + 1, i]
        all(isfinite, (z00, z10, z11, z01)) || continue
        a00, a10, a11, a01 = z00 > c, z10 > c, z11 > c, z01 > c
        x0, x1, y0, y1 = x[i], x[i + 1], y[j], y[j + 1]
        empty!(E)
        # Crossings on the edges: bottom, right, top, left
        a00 != a10 && push!(E, (x0 + (c - z00) / (z10 - z00) * (x1 - x0), y0))
        a10 != a11 && push!(E, (x1, y0 + (c - z10) / (z11 - z10) * (y1 - y0)))
        a01 != a11 && push!(E, (x0 + (c - z01) / (z11 - z01) * (x1 - x0), y1))
        a00 != a01 && push!(E, (x0, y0 + (c - z00) / (z01 - z00) * (y1 - y0)))
        if length(E) == 2
            push!(segs, (E[1]..., E[2]...))
        elseif length(E) == 4
            if ((z00 + z10 + z11 + z01) / 4 > c) == a00
                # Corners 00 and 11 connected through the centre: cut off 10 and 01
                push!(segs, (E[1]..., E[2]...))
                push!(segs, (E[3]..., E[4]...))
            else
                push!(segs, (E[4]..., E[1]...))
                push!(segs, (E[2]..., E[3]...))
            end
        end
    end
    return segs
end

function draw_contour(io::IO, s::Series, c::String, sx, sy, clims)
    lo, hi = clims
    span = hi > lo ? hi - lo : 1.0
    for lev in s.levels
        segs = contour_segments(s.x, s.y, s.zmat, lev)
        isempty(segs) && continue
        col = isempty(c) ? colormap((lev - lo) / span) : c
        d = IOBuffer()
        for (xa, ya, xb, yb) in segs
            Xa, Ya, Xb, Yb = sx(xa), sy(ya), sx(xb), sy(yb)
            all(isfinite, (Xa, Ya, Xb, Yb)) || continue
            print(d, "M", f2(Xa), ",", f2(Ya), "L", f2(Xb), ",", f2(Yb))
        end
        println(io, "<path d=\"", String(take!(d)), "\" fill=\"none\" ", stroke_attrs(s, col),
                " stroke-linecap=\"round\"/>")
    end
    return nothing
end

function draw_box(io::IO, s::Series, c::String, sx, sy)
    w = groupwidth(s)
    fo = f2(0.45 * s.alpha)
    for (i, g) in enumerate(s.groups)
        isempty(g) && continue
        q1, med, q3, wlo, whi, out = box_stats(g)
        p = s.x[i]
        Xa, Xb, Xc = sx(p - w / 2), sx(p + w / 2), sx(p)
        Xca, Xcb = sx(p - w / 4), sx(p + w / 4)
        Y1, Ym, Y3, Ylo, Yhi = sy(q1), sy(med), sy(q3), sy(wlo), sy(whi)
        all(isfinite, (Xa, Xb, Xc, Y1, Ym, Y3, Ylo, Yhi)) || continue
        xa, xb = minmax(Xa, Xb)
        ya, yb = minmax(Y1, Y3)
        print(io, "<g stroke=\"$c\" stroke-width=\"1.2\">",
              "<line x1=\"$(f2(Xc))\" y1=\"$(f2(Y3))\" x2=\"$(f2(Xc))\" y2=\"$(f2(Yhi))\"/>",
              "<line x1=\"$(f2(Xc))\" y1=\"$(f2(Y1))\" x2=\"$(f2(Xc))\" y2=\"$(f2(Ylo))\"/>",
              "<line x1=\"$(f2(Xca))\" y1=\"$(f2(Yhi))\" x2=\"$(f2(Xcb))\" y2=\"$(f2(Yhi))\"/>",
              "<line x1=\"$(f2(Xca))\" y1=\"$(f2(Ylo))\" x2=\"$(f2(Xcb))\" y2=\"$(f2(Ylo))\"/>",
              "<rect x=\"$(f2(xa))\" y=\"$(f2(ya))\" width=\"$(f2(xb - xa))\" height=\"$(f2(yb - ya))\" ",
              "fill=\"$c\" fill-opacity=\"$fo\"/>",
              "<line x1=\"$(f2(xa))\" y1=\"$(f2(Ym))\" x2=\"$(f2(xb))\" y2=\"$(f2(Ym))\" stroke-width=\"2\"/>",
              "</g>")
        if !isempty(out)
            print(io, "<g fill=\"none\" stroke=\"$c\" stroke-width=\"1\">")
            for o in out
                Yo = sy(o)
                isfinite(Yo) && print(io, "<circle cx=\"$(f2(Xc))\" cy=\"$(f2(Yo))\" r=\"2.5\"/>")
            end
            print(io, "</g>")
        end
        println(io)
    end
    return nothing
end

function draw_violin(io::IO, s::Series, c::String, sx, sy)
    w = groupwidth(s)
    fo = f2(0.45 * s.alpha)
    for (i, g) in enumerate(s.groups)
        isempty(g) && continue
        ys, dens = kde_curve(g)
        dmax = maximum(dens)
        p = s.x[i]
        right = [(sx(p + w / 2 * d / dmax), sy(y)) for (y, d) in zip(ys, dens)]
        left = [(sx(p - w / 2 * d / dmax), sy(y)) for (y, d) in zip(ys, dens)]
        pts = vcat(right, reverse(left))
        all(q -> isfinite(q[1]) && isfinite(q[2]), pts) || continue
        println(io, "<polygon points=\"", pts_attr(pts), "\" fill=\"$c\" fill-opacity=\"$fo\" ",
                "stroke=\"$c\" stroke-width=\"1\" stroke-linejoin=\"round\"/>")
        # Inner box: interquartile range and median
        q1, med, q3 = box_stats(g)
        Xc, Y1, Y3, Ym = sx(p), sy(q1), sy(q3), sy(med)
        all(isfinite, (Xc, Y1, Y3, Ym)) || continue
        println(io, "<line x1=\"$(f2(Xc))\" y1=\"$(f2(Y1))\" x2=\"$(f2(Xc))\" y2=\"$(f2(Y3))\" ",
                "stroke=\"#333333\" stroke-width=\"3\" stroke-linecap=\"round\"/>",
                "<circle cx=\"$(f2(Xc))\" cy=\"$(f2(Ym))\" r=\"2.5\" fill=\"white\"/>")
    end
    return nothing
end

function draw_quiver(io::IO, s::Series, c::String, sx, sy)
    print(io, "<g ", stroke_attrs(s, c), " stroke-linecap=\"round\" fill=\"$c\" fill-opacity=\"$(f2(s.alpha))\">")
    a = deg2rad(25)
    for i in eachindex(s.x)
        X1, Y1 = sx(s.x[i]), sy(s.y[i])
        X2, Y2 = sx(s.x[i] + s.u[i]), sy(s.y[i] + s.v[i])
        all(isfinite, (X1, Y1, X2, Y2)) || continue
        L = hypot(X2 - X1, Y2 - Y1)
        L < 1e-9 && continue
        ux, uy = (X2 - X1) / L, (Y2 - Y1) / L
        hl = min(8.0, 0.35L)                     # arrowhead length
        # Arrowhead corners: the direction rotated by ±a, pointing back from the tip
        P1 = (X2 - hl * (ux * cos(a) - uy * sin(a)), Y2 - hl * (uy * cos(a) + ux * sin(a)))
        P2 = (X2 - hl * (ux * cos(a) + uy * sin(a)), Y2 - hl * (uy * cos(a) - ux * sin(a)))
        print(io, "<line x1=\"$(f2(X1))\" y1=\"$(f2(Y1))\" x2=\"$(f2(X2 - 0.7hl * ux))\" y2=\"$(f2(Y2 - 0.7hl * uy))\"/>",
              "<polygon points=\"", pts_attr(((X2, Y2), P1, P2)), "\" stroke=\"none\"/>")
    end
    println(io, "</g>")
    return nothing
end

function draw_series(io::IO, s::Series, c::String, sx, sy, box, clims)
    px0, px1, py0, py1 = box
    k = s.kind
    if k === :heatmap
        draw_heatmap(io, s, sx, sy, clims)
        return nothing
    elseif k === :contour
        draw_contour(io, s, c, sx, sy, clims)
        return nothing
    elseif k === :hline || k === :vline
        s.ls === :none && return nothing
        attrs = stroke_attrs(s, c)
        for v in (k === :hline ? s.y : s.x)
            if k === :hline
                Y = sy(v)
                isfinite(Y) && println(io, "<line x1=\"$(f2(px0))\" y1=\"$(f2(Y))\" x2=\"$(f2(px1))\" y2=\"$(f2(Y))\" ", attrs, "/>")
            else
                X = sx(v)
                isfinite(X) && println(io, "<line x1=\"$(f2(X))\" y1=\"$(f2(py0))\" x2=\"$(f2(X))\" y2=\"$(f2(py1))\" ", attrs, "/>")
            end
        end
        return nothing
    elseif k === :bar
        draw_bars(io, s, c, sx, sy, box)
        draw_errorbars(io, s, c, sx, sy, box)
        return nothing
    elseif k === :box
        draw_box(io, s, c, sx, sy)
        return nothing
    elseif k === :violin
        draw_violin(io, s, c, sx, sy)
        return nothing
    elseif k === :quiver
        draw_quiver(io, s, c, sx, sy)
        return nothing
    end
    # Line and scatter series
    isempty(s.bandlo) || draw_band(io, s, c, sx, sy)
    if k === :line && s.ls !== :none
        for seg in pixel_segments(s.x, s.y, sx, sy)
            println(io, "<polyline points=\"", pts_attr(stepped(seg, s.steps)), "\" fill=\"none\" ",
                    stroke_attrs(s, c), " stroke-linejoin=\"round\" stroke-linecap=\"round\"/>")
        end
    end
    draw_errorbars(io, s, c, sx, sy, box)
    if s.marker !== :none
        marker_group_open(io, c, s.alpha)
        for (x, y) in zip(s.x, s.y)
            X, Y = sx(x), sy(y)
            (isfinite(X) && isfinite(Y)) || continue
            draw_marker(io, s.marker, X, Y, s.ms)
        end
        println(io, "</g>")
    end
    return nothing
end

# ---------------------------------------------------------------- legend

# Amount of data drawn inside the pixel box (x0, y0, x1, y1): markers and
# vertices count 1, line segments are sampled every ~4 px, filled bands count 5
# per sample, bars count 10,
# reference lines crossing the box count 50.
function legend_overlap(fig::Figure, sx, sy, x0::Float64, y0::Float64, x1::Float64, y1::Float64)
    inbox(X, Y) = x0 <= X <= x1 && y0 <= Y <= y1
    n = 0
    for s in fig.series
        k = s.kind
        if k === :bar
            w = barwidth(s)
            for i in eachindex(s.x)
                p, v = s.x[i], s.y[i]
                b = isempty(s.base) ? 0.0 : s.base[i]
                if s.horizontal
                    xa, xb = minmax(sx(v), sx(b))
                    ya, yb = minmax(sy(p + w / 2), sy(p - w / 2))
                else
                    xa, xb = minmax(sx(p - w / 2), sx(p + w / 2))
                    ya, yb = minmax(sy(v), sy(b))
                end
                (xa < x1 && xb > x0 && ya < y1 && yb > y0) && (n += 10)
            end
            continue
        elseif k === :hline
            for v in s.y
                Y = sy(v)
                (y0 <= Y <= y1) && (n += 50)
            end
            continue
        elseif k === :vline
            for v in s.x
                X = sx(v)
                (x0 <= X <= x1) && (n += 50)
            end
            continue
        elseif k === :heatmap || k === :contour
            continue
        elseif k === :box || k === :violin
            w = groupwidth(s)
            for (i, g) in enumerate(s.groups)
                isempty(g) && continue
                xa, xb = minmax(sx(s.x[i] - w / 2), sx(s.x[i] + w / 2))
                ya, yb = minmax(sy(minimum(g)), sy(maximum(g)))
                (xa < x1 && xb > x0 && ya < y1 && yb > y0) && (n += 10)
            end
            continue
        end
        # Filled bands: each sample whose vertical span crosses the box counts 5
        for i in eachindex(s.bandlo)
            X = sx(s.x[i])
            Ya, Yb = minmax(sy(s.bandlo[i]), sy(s.bandhi[i]))
            (x0 <= X <= x1 && Ya < y1 && Yb > y0) && (n += 5)
        end
        drawline = k === :line && s.ls !== :none
        havePrev = false
        PX = PY = 0.0
        for (x, y) in zip(s.x, s.y)
            X, Y = sx(x), sy(y)
            if !(isfinite(X) && isfinite(Y))
                havePrev = false
                continue
            end
            inbox(X, Y) && (n += 1)
            if drawline && havePrev
                m = ceil(Int, hypot(X - PX, Y - PY) / 4)
                for i in 1:(m - 1)
                    t = i / m
                    inbox(PX + t * (X - PX), PY + t * (Y - PY)) && (n += 1)
                end
            end
            PX, PY = X, Y
            havePrev = true
        end
    end
    return n
end

# Legend items: (series, colour) for every labelled series
legend_items(series, colors) =
    [(s, isempty(c) ? colormap(0.6) : c) for (s, c) in zip(series, colors) if !isempty(s.label)]

function legend_size(fig::Figure, items)
    fs = fig.fontsize
    tw = maximum(it -> estwidth(it[1].label, fs), items)
    return 8 + 24.0 + 6 + tw + 8, 6 + (fs + 6) * length(items) + 2
end

# Top-left corner of a legend placed inside the plot box (px0, px1, py0, py1).
# :best picks the corner with the least data underneath (needs sx, sy).
function legend_corner(fig::Figure, items, pos::Symbol, box, sx = nothing, sy = nothing;
                       twin = nothing, sy2 = nothing)
    px0, px1, py0, py1 = box
    w, h = legend_size(fig, items)
    inset = 8.0
    corner(p) = (p in (:topleft, :bottomleft) ? px0 + inset : px1 - inset - w,
                 p in (:bottomleft, :bottomright) ? py1 - inset - h : py0 + inset)
    if pos === :best && sx === nothing
        pos = :topright
    elseif pos === :best
        # First corner with the least overlap wins (ties keep the topright default)
        scores = map(LEGEND_CORNERS) do p
            cx, cy = corner(p)
            legend_overlap(fig, sx, sy, cx, cy, cx + w, cy + h) +
                (twin === nothing ? 0 : legend_overlap(twin, sx, sy2, cx, cy, cx + w, cy + h))
        end
        pos = LEGEND_CORNERS[argmin(collect(scores))]
    elseif pos in LEGEND_OUTER
        pos = :topright                          # caller did not reserve outer space
    end
    return corner(pos)
end

function draw_legend_box(io::IO, fig::Figure, items, x0::Float64, y0::Float64)
    fs = fig.fontsize
    rowh = fs + 6
    sw = 24.0                                    # width of the line sample
    w, h = legend_size(fig, items)
    println(io, "<rect x=\"$(f2(x0))\" y=\"$(f2(y0))\" width=\"$(f2(w))\" height=\"$(f2(h))\" ",
            "fill=\"white\" fill-opacity=\"0.85\" stroke=\"#cccccc\" stroke-width=\"1\"/>")
    for (i, (s, c)) in enumerate(items)
        cy = y0 + 4 + rowh * (i - 0.5)
        xa = x0 + 8
        xb = xa + sw
        if s.kind in (:bar, :surface, :heatmap, :box, :violin)
            fa = s.kind in (:box, :violin) ? 0.45 * s.alpha : s.alpha
            print(io, "<rect x=\"$(f2(xa + 4))\" y=\"$(f2(cy - 0.35fs))\" width=\"$(f2(sw - 8))\" ",
                  "height=\"$(f2(0.7fs))\" fill=\"$c\" fill-opacity=\"$(f2(fa))\" stroke=\"$c\"/>")
        else
            if !isempty(s.bandlo)
                fa = isnan(s.fillalpha) ? 0.3 : s.fillalpha
                print(io, "<rect x=\"$(f2(xa))\" y=\"$(f2(cy - 0.35fs))\" width=\"$(f2(sw))\" ",
                      "height=\"$(f2(0.7fs))\" fill=\"$c\" fill-opacity=\"$(f2(fa))\"/>")
            end
            if s.kind in (:line, :wireframe, :hline, :vline, :contour, :quiver) && s.ls !== :none
                print(io, "<line x1=\"$(f2(xa))\" y1=\"$(f2(cy))\" x2=\"$(f2(xb))\" y2=\"$(f2(cy))\" ",
                      stroke_attrs(s, c), "/>")
            end
            if s.marker !== :none
                marker_group_open(io, c, s.alpha)
                draw_marker(io, s.marker, (xa + xb) / 2, cy, min(s.ms, 0.4fs))
                print(io, "</g>")
            end
        end
        println(io, "<text x=\"$(f2(xb + 6))\" y=\"$(f2(cy + 0.35fs))\">", xmlesc(s.label), "</text>")
    end
    return nothing
end

# Colours for a list of series: given colour, colormap ("") or the next palette colour
function series_colors(series)
    colors = String[]
    k = 0
    for s in series
        if !isempty(s.color)
            push!(colors, s.color)
        elseif s.kind === :heatmap || s.kind === :contour || (s.kind === :surface)
            push!(colors, "")
        else
            k += 1
            push!(colors, PALETTE[mod1(k, length(PALETTE))])
        end
    end
    return colors
end

# ---------------------------------------------------------------- figure

svg_open(io::IO, W::Real, H::Real, fs::Real, attrs::String) =
    println(io, "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"$(f2(W))\" height=\"$(f2(H))\" ",
            "viewBox=\"0 0 $(f2(W)) $(f2(H))\" font-family=\"Helvetica, Arial, sans-serif\" ",
            "font-size=\"$(f2(fs))\" fill=\"#222222\"", attrs, ">")

# Draw a figure's content (everything inside <svg>) in a W × H area at the origin
function render_body(io::IO, fig::Figure, W::Real, H::Real)
    if any(is3d, fig.series)
        render3d_body(io, fig, W, H)
    elseif fig.polar
        render_polar_body(io, fig, W, H)
    else
        render2d_body(io, fig, W, H)
    end
    return nothing
end

"""
    render(io, fig)

Write `fig` as a standalone SVG document to `io`. A twin axis renders its parent figure.
"""
function render(io::IO, fig::Figure)
    fig.parent === nothing || return render(io, fig.parent)
    svg_open(io, fig.width, fig.height, fig.fontsize, hover_attrs((fig,)))
    render_body(io, fig, fig.width, fig.height)
    println(io, "</svg>")
    return nothing
end

function render(io::IO, g::PlotGrid)
    W, H, fs = g.width, g.height, g.fontsize
    svg_open(io, W, H, fs, hover_attrs(g.figs))
    println(io, "<rect width=\"$(f2(W))\" height=\"$(f2(H))\" fill=\"white\"/>")
    top = isempty(g.title) ? 0.0 : 1.6fs + 12
    if !isempty(g.title)
        println(io, "<text x=\"$(f2(W / 2))\" y=\"$(f2(10 + 1.3fs))\" text-anchor=\"middle\" ",
                "font-size=\"$(f2(1.35fs))\" font-weight=\"bold\">", xmlesc(g.title), "</text>")
    end
    cw = W / g.cols
    ch = (H - top) / g.rows
    for (k, f0) in enumerate(g.figs)
        f = f0.parent === nothing ? f0 : f0.parent
        r, c = divrem(k - 1, g.cols)
        println(io, "<g transform=\"translate($(f2(c * cw)),$(f2(top + r * ch)))\">")
        render_body(io, f, cw, ch)
        println(io, "</g>")
    end
    println(io, "</svg>")
    return nothing
end

function render2d_body(io::IO, fig::Figure, W::Real, H::Real)
    fs = fig.fontsize
    tw = fig.twin
    hastwin = tw !== nothing && !isempty(tw.series)
    (xlo, xhi), (ylo, yhi) = axis_limits(fig)
    tx, ty = tfun(fig.xscale), tfun(fig.yscale)
    catx = fig.xticklabels !== nothing
    caty = fig.yticklabels !== nothing

    # --- ticks (positions in axis coordinates); user ticks override the automatic ones ---
    if fig.xticks !== nothing
        xt, xl = user_ticks(fig.xticks, tx, xlo, xhi)
    elseif catx
        idx = [i for i in eachindex(fig.xticklabels) if xlo <= i <= xhi]
        xt, xl = Float64.(idx), fig.xticklabels[idx]
    else
        xt, xl = axis_ticks(xlo, xhi, fig.xscale, clamp(round(Int, W / 80), 3, 12))
    end
    if fig.yticks !== nothing
        yt, yl = user_ticks(fig.yticks, ty, ylo, yhi)
    elseif caty
        idx = [i for i in eachindex(fig.yticklabels) if ylo <= i <= yhi]
        yt, yl = Float64.(idx), fig.yticklabels[idx]
    else
        yt, yl = axis_ticks(ylo, yhi, fig.yscale, clamp(round(Int, H / 70), 3, 10))
    end

    # --- secondary y axis ---
    if hastwin
        y2lo, y2hi = twin_ylimits(tw)
        ty2 = tfun(tw.yscale)
        y2t, y2l = axis_ticks(y2lo, y2hi, tw.yscale, clamp(round(Int, H / 70), 3, 10))
    else
        y2lo, y2hi = 0.0, 1.0
        ty2 = identity
        y2t, y2l = Float64[], String[]
    end

    # --- colours, legend items, colorbar ---
    allseries = hastwin ? vcat(fig.series, tw.series) : fig.series
    colors = series_colors(allseries)
    items = legend_items(allseries, colors)
    showleg = fig.legend !== :none && !isempty(items)
    outer = showleg && fig.legend in LEGEND_OUTER
    legw, legh = showleg ? legend_size(fig, items) : (0.0, 0.0)
    cbar = showcolorbar(fig)
    clo, chi = color_limits(fig)
    cbw = cbar ? colorbar_width(fig, clo, chi) : 0.0

    # --- layout (margins depend on estimated text sizes) ---
    tick = 5.0
    gap = 4.0
    ylw = isempty(yl) ? 0.0 : maximum(s -> estwidth(s, fs), yl)
    left = 8.0 + (isempty(fig.ylabel) ? 0.0 : 1.3fs + 4) + ylw + tick + gap
    twinw = 0.0
    if hastwin
        y2lw = isempty(y2l) ? 0.0 : maximum(s -> estwidth(s, fs), y2l)
        twinw = tick + gap + y2lw + (isempty(tw.ylabel) ? 0.0 : 1.3fs + 4) + 4
    end
    right = max(15.0, (isempty(xl) ? 0.0 : estwidth(last(xl), fs) / 2) + 5, twinw) +
            cbw + (outer ? legw + 10 : 0.0)
    top = isempty(fig.title) ? 12.0 : 1.5fs + 16
    rot = fig.xrotation
    xlh = fs                                     # height taken by the x tick labels
    if rot != 0 && !isempty(xl)
        xlw = maximum(s -> estwidth(s, fs), xl)
        xlh = xlw * abs(sind(rot)) + fs * abs(cosd(rot))
    end
    bottom = tick + gap + xlh + 8 + (isempty(fig.xlabel) ? 0.0 : 1.3fs + 2)
    px0, px1 = left, W - right
    py0, py1 = top, H - bottom
    # Fixed aspect ratio (linear axes only): shrink one direction and centre the box
    if isfinite(fig.aspect) && fig.aspect > 0 && fig.xscale === :identity && fig.yscale === :identity
        kx = (px1 - px0) / (xhi - xlo)
        ky = (py1 - py0) / (yhi - ylo)
        if ky > fig.aspect * kx
            h = fig.aspect * kx * (yhi - ylo)
            py0, py1 = (py0 + py1) / 2 - h / 2, (py0 + py1) / 2 + h / 2
        else
            w = ky / fig.aspect * (xhi - xlo)
            px0, px1 = (px0 + px1) / 2 - w / 2, (px0 + px1) / 2 + w / 2
        end
    end
    box = (px0, px1, py0, py1)
    # Axis coordinate -> pixel, and data value -> pixel
    sxt(t) = px0 + (t - xlo) / (xhi - xlo) * (px1 - px0)
    syt(t) = py1 - (t - ylo) / (yhi - ylo) * (py1 - py0)
    sy2t(t) = py1 - (t - y2lo) / (y2hi - y2lo) * (py1 - py0)
    sx(x) = sxt(tx(x))
    sy(y) = syt(ty(y))
    sy2(y) = sy2t(ty2(y))

    SVG_ID[] += 1
    clip = "trazo-clip-$(SVG_ID[])"

    println(io, "<rect width=\"$(f2(W))\" height=\"$(f2(H))\" fill=\"white\"/>")
    println(io, "<defs><clipPath id=\"$clip\"><rect x=\"$(f2(px0))\" y=\"$(f2(py0))\" ",
            "width=\"$(f2(px1 - px0))\" height=\"$(f2(py1 - py0))\"/></clipPath></defs>")

    # --- grid (no grid lines along a categorical axis) ---
    if fig.grid
        print(io, "<g stroke=\"#e6e6e6\" stroke-width=\"1\">")
        for x in (catx ? Float64[] : xt)
            X = f2(sxt(x))
            print(io, "<line x1=\"$X\" y1=\"$(f2(py0))\" x2=\"$X\" y2=\"$(f2(py1))\"/>")
        end
        for y in (caty ? Float64[] : yt)
            Y = f2(syt(y))
            print(io, "<line x1=\"$(f2(px0))\" y1=\"$Y\" x2=\"$(f2(px1))\" y2=\"$Y\"/>")
        end
        println(io, "</g>")
    end

    # --- data (series of the twin use the secondary y axis) ---
    println(io, "<g clip-path=\"url(#$clip)\">")
    nprimary = length(fig.series)
    for (i, s) in enumerate(allseries)
        draw_series(io, s, colors[i], sx, i <= nprimary ? sy : sy2, box, (clo, chi))
    end
    println(io, "</g>")

    # --- annotations ---
    for a in fig.annotations
        X, Y = sx(a.x), sy(a.y)
        (isfinite(X) && isfinite(Y)) || continue
        anchor = a.halign === :left ? "start" : a.halign === :right ? "end" : "middle"
        println(io, "<text x=\"$(f2(X))\" y=\"$(f2(Y + 0.35 * a.fontsize))\" text-anchor=\"$anchor\" ",
                "font-size=\"$(f2(a.fontsize))\" fill=\"$(a.color)\">", xmlesc(a.text), "</text>")
    end

    # --- frame, ticks and tick labels ---
    println(io, "<rect x=\"$(f2(px0))\" y=\"$(f2(py0))\" width=\"$(f2(px1 - px0))\" height=\"$(f2(py1 - py0))\" ",
            "fill=\"none\" stroke=\"#333333\" stroke-width=\"1\"/>")
    print(io, "<g stroke=\"#333333\" stroke-width=\"1\">")
    for x in xt
        X = f2(sxt(x))
        print(io, "<line x1=\"$X\" y1=\"$(f2(py1))\" x2=\"$X\" y2=\"$(f2(py1 + tick))\"/>")
    end
    for y in yt
        Y = f2(syt(y))
        print(io, "<line x1=\"$(f2(px0 - tick))\" y1=\"$Y\" x2=\"$(f2(px0))\" y2=\"$Y\"/>")
    end
    for y in y2t
        Y = f2(sy2t(y))
        print(io, "<line x1=\"$(f2(px1))\" y1=\"$Y\" x2=\"$(f2(px1 + tick))\" y2=\"$Y\"/>")
    end
    println(io, "</g>")
    if rot == 0
        print(io, "<g text-anchor=\"middle\">")
        for (x, lab) in zip(xt, xl)
            print(io, "<text x=\"$(f2(sxt(x)))\" y=\"$(f2(py1 + tick + gap + 0.8fs))\">", xmlesc(lab), "</text>")
        end
    else
        # Rotated labels end at the tick (counter-clockwise rotation for positive angles)
        print(io, "<g text-anchor=\"$(rot > 0 ? "end" : "start")\">")
        for (x, lab) in zip(xt, xl)
            X, Y = sxt(x), py1 + tick + gap + 0.35fs
            print(io, "<text transform=\"translate($(f2(X)),$(f2(Y))) rotate($(f2(-rot)))\" y=\"$(f2(0.35fs))\">",
                  xmlesc(lab), "</text>")
        end
    end
    println(io, "</g>")
    print(io, "<g text-anchor=\"end\">")
    for (y, lab) in zip(yt, yl)
        print(io, "<text x=\"$(f2(px0 - tick - gap))\" y=\"$(f2(syt(y) + 0.35fs))\">", xmlesc(lab), "</text>")
    end
    println(io, "</g>")
    if hastwin
        print(io, "<g text-anchor=\"start\">")
        for (y, lab) in zip(y2t, y2l)
            print(io, "<text x=\"$(f2(px1 + tick + gap))\" y=\"$(f2(sy2t(y) + 0.35fs))\">", xmlesc(lab), "</text>")
        end
        println(io, "</g>")
        if !isempty(tw.ylabel)
            y2lw = isempty(y2l) ? 0.0 : maximum(s -> estwidth(s, fs), y2l)
            println(io, "<text transform=\"translate($(f2(px1 + tick + gap + y2lw + 4 + fs)),$(f2((py0 + py1) / 2))) rotate(-90)\" ",
                    "text-anchor=\"middle\">", xmlesc(tw.ylabel), "</text>")
        end
    end

    # --- colorbar and legend ---
    cbar && draw_colorbar(io, fig, px1 + twinw + CBAR_GAP, py0, py1, clo, chi)
    if showleg
        if outer
            lx = px1 + twinw + cbw + 10
            ly = fig.legend === :outerright ? (py0 + py1) / 2 - legh / 2 : py0
        else
            lx, ly = legend_corner(fig, items, fig.legend, box, sx, sy;
                                   twin = hastwin ? tw : nothing, sy2 = sy2)
        end
        draw_legend_box(io, fig, items, Float64(lx), Float64(ly))
    end

    # --- title and axis labels ---
    cx = (px0 + px1) / 2
    if !isempty(fig.title)
        println(io, "<text x=\"$(f2(cx))\" y=\"$(f2(py0 - 10))\" text-anchor=\"middle\" ",
                "font-size=\"$(f2(1.25fs))\" font-weight=\"bold\">", xmlesc(fig.title), "</text>")
    end
    if !isempty(fig.xlabel)
        println(io, "<text x=\"$(f2(cx))\" y=\"$(f2(py1 + tick + gap + xlh + fs + 6))\" text-anchor=\"middle\">",
                xmlesc(fig.xlabel), "</text>")
    end
    if !isempty(fig.ylabel)
        println(io, "<text transform=\"translate($(f2(px0 - tick - gap - ylw - 4 - 0.3fs)),$(f2((py0 + py1) / 2))) rotate(-90)\" ",
                "text-anchor=\"middle\">", xmlesc(fig.ylabel), "</text>")
    end

    # --- tooltips ---
    xtext(v) = hover_text(v, (xlo, xhi), fig.xscale, fig.xticklabels)
    ytext(v) = hover_text(v, (ylo, yhi), fig.yscale, fig.yticklabels)
    y2text(v) = hover_text(v, (y2lo, y2hi), hastwin ? tw.yscale : :identity, nothing)
    layer = String[]
    for (i, s) in enumerate(allseries)
        primary = i <= nprimary
        hovers(primary ? fig : tw, s) || continue
        points = hover_points(s, sx, primary ? sy : sy2, box, xtext, primary ? ytext : y2text)
        push!(layer, hover_series(s, colors[i], points))
    end
    draw_hover(io, layer, W, H)
    return nothing
end

# Polar axes: x = angle (radians, counter-clockwise from the right), y = radius
function render_polar_body(io::IO, fig::Figure, W::Real, H::Real)
    fs = fig.fontsize
    rs = Float64[]
    for s in fig.series, r in s.y
        isfinite(r) && push!(rs, abs(r))
    end
    rmax = fig.ylims !== nothing ? fig.ylims[2] : (isempty(rs) ? 1.0 : maximum(rs))
    rmax > 0 || (rmax = 1.0)
    _, rstep = niceticks(0.0, rmax; target = 5)
    rlim = ceil(rmax / rstep - 1e-9) * rstep
    rticks = [k * rstep for k in 1:round(Int, rlim / rstep)]
    rlabels = ticklabels(rticks, rstep)

    colors = series_colors(fig.series)
    items = legend_items(fig.series, colors)
    pos = fig.legend === :best ? :outertopright : fig.legend
    showleg = pos !== :none && !isempty(items)
    outer = showleg && pos in LEGEND_OUTER
    legw, legh = showleg ? legend_size(fig, items) : (0.0, 0.0)

    top = isempty(fig.title) ? 8.0 : 1.5fs + 12
    margin = 1.6fs + 6                              # room for the angle labels
    availW = W - 2margin - (outer ? legw + 10 : 0.0)
    availH = H - top - 2margin
    R = max(10.0, min(availW, availH) / 2)
    cx = margin + availW / 2
    cy = top + margin + availH / 2
    pr(r, θ) = (cx + R * r / rlim * cos(θ), cy - R * r / rlim * sin(θ))

    SVG_ID[] += 1
    clip = "trazo-clip-$(SVG_ID[])"
    println(io, "<rect width=\"$(f2(W))\" height=\"$(f2(H))\" fill=\"white\"/>")
    println(io, "<defs><clipPath id=\"$clip\"><circle cx=\"$(f2(cx))\" cy=\"$(f2(cy))\" r=\"$(f2(R))\"/></clipPath></defs>")

    # --- grid: circles at the radial ticks, spokes every 30° ---
    if fig.grid
        print(io, "<g stroke=\"#e6e6e6\" stroke-width=\"1\" fill=\"none\">")
        for r in rticks[1:(end - 1)]
            print(io, "<circle cx=\"$(f2(cx))\" cy=\"$(f2(cy))\" r=\"$(f2(R * r / rlim))\"/>")
        end
        for deg in 0:30:330
            X, Y = pr(rlim, deg2rad(deg))
            print(io, "<line x1=\"$(f2(cx))\" y1=\"$(f2(cy))\" x2=\"$(f2(X))\" y2=\"$(f2(Y))\"/>")
        end
        println(io, "</g>")
    end

    # --- data ---
    println(io, "<g clip-path=\"url(#$clip)\">")
    for (s, c) in zip(fig.series, colors)
        pts = [pr(r, θ) for (θ, r) in zip(s.x, s.y)]
        if s.kind === :line && s.ls !== :none
            cur = NTuple{2,Float64}[]
            for p in vcat(pts, [(NaN, NaN)])
                if isfinite(p[1]) && isfinite(p[2])
                    push!(cur, p)
                else
                    length(cur) > 1 && println(io, "<polyline points=\"", pts_attr(cur), "\" fill=\"none\" ",
                                               stroke_attrs(s, c), " stroke-linejoin=\"round\" stroke-linecap=\"round\"/>")
                    empty!(cur)
                end
            end
        end
        if s.marker !== :none
            marker_group_open(io, c, s.alpha)
            for p in pts
                (isfinite(p[1]) && isfinite(p[2])) && draw_marker(io, s.marker, p[1], p[2], s.ms)
            end
            println(io, "</g>")
        end
    end
    println(io, "</g>")

    # --- frame and labels ---
    println(io, "<circle cx=\"$(f2(cx))\" cy=\"$(f2(cy))\" r=\"$(f2(R))\" fill=\"none\" stroke=\"#333333\" stroke-width=\"1\"/>")
    print(io, "<g text-anchor=\"middle\">")
    for deg in 0:30:330
        θ = deg2rad(deg)
        X, Y = cx + (R + 0.9fs) * cos(θ), cy - (R + 0.9fs) * sin(θ)
        print(io, "<text x=\"$(f2(X))\" y=\"$(f2(Y + 0.35fs))\">$(deg)°</text>")
    end
    println(io, "</g>")
    print(io, "<g text-anchor=\"start\" fill=\"#555555\" font-size=\"$(f2(0.85fs))\">")
    for (r, lab) in zip(rticks, rlabels)
        X, Y = pr(r, deg2rad(75))
        print(io, "<text x=\"$(f2(X + 3))\" y=\"$(f2(Y))\">", xmlesc(lab), "</text>")
    end
    println(io, "</g>")

    if showleg
        if outer
            lx = cx + R + margin + 10
            ly = pos === :outerright ? cy - legh / 2 : top + margin
        else
            lx, ly = legend_corner(fig, items, pos, (cx - R, cx + R, cy - R, cy + R))
        end
        draw_legend_box(io, fig, items, Float64(lx), Float64(ly))
    end
    if !isempty(fig.title)
        println(io, "<text x=\"$(f2(cx))\" y=\"$(f2(8 + 1.25fs))\" text-anchor=\"middle\" ",
                "font-size=\"$(f2(1.25fs))\" font-weight=\"bold\">", xmlesc(fig.title), "</text>")
    end

    # --- tooltips (angle in degrees, like the axis labels) ---
    layer = String[]
    for (s, c) in zip(fig.series, colors)
        (hovers(fig, s) && s.kind !== :bar) || continue
        points = String[]
        for (i, (θ, r)) in enumerate(zip(s.x, s.y))
            X, Y = pr(r, θ)
            hypot(X - cx, Y - cy) <= R + 0.5 || continue
            angle = hover_text(mod(rad2deg(θ), 360), (0.0, 1000.0), :identity, nothing) * "°"
            push!(points, hover_point(s, i, X, Y, angle, hover_text(r, (0.0, rlim), :identity, nothing)))
        end
        push!(layer, hover_series(s, c, points))
    end
    draw_hover(io, layer, W, H)
    return nothing
end
