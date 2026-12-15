using Test
using Trazo

@testset "ticks" begin
    t, s = Trazo.niceticks(0.0, 1.0; target = 6)
    @test s ≈ 0.2
    @test Trazo.ticklabels(t, s) == ["0.0", "0.2", "0.4", "0.6", "0.8", "1.0"]

    t, s = Trazo.niceticks(-3.2, 47.0; target = 6)
    @test s == 10.0
    @test Trazo.ticklabels(t, s) == ["0", "10", "20", "30", "40"]

    t, s = Trazo.niceticks(-1.0, 1.0; target = 5)
    @test Trazo.ticklabels(t, s) == ["−1.0", "−0.5", "0.0", "0.5", "1.0"]

    t, s = Trazo.niceticks(0.0, 2.0e6; target = 5)
    @test all(occursin("e", l) || l == "0" for l in Trazo.ticklabels(t, s))
end

@testset "svg output" begin
    x = range(0, 2π; length = 50)
    fig = plot(x, sin.(x); label = "sin", title = "Test <&>", xlabel = "x", ylabel = "y")
    plot!(x, cos.(x); label = "cos", ls = :dash)
    scatter!(x[1:5:end], sin.(x[1:5:end]); marker = :square, label = "samples")
    svg = svgstring(fig)
    @test startswith(svg, "<svg")
    @test endswith(strip(svg), "</svg>")
    @test count("<polyline", svg) == 2
    @test occursin("stroke-dasharray", svg)
    @test occursin("Test &lt;&amp;&gt;", svg)
    @test count("<rect", svg) >= 10            # background, clip, frame, legend, markers

    # NaN breaks a line into two polylines
    fig2 = plot([1, 2, 3, 4, 5], [1, 2, NaN, 4, 5])
    @test count("<polyline", svgstring(fig2)) == 2

    # Categorical bars
    fig3 = bar(["A", "B", "C"], [3, 5, 2]; color = :teal)
    svg3 = svgstring(fig3)
    @test occursin(">B</text>", svg3)
    @test occursin("fill=\"teal\"", svg3)
    # Categorical axis: only horizontal grid lines (all with the same x1)
    grid3 = match(r"<g stroke=\"#e6e6e6\"[^>]*>(.*?)</g>", svg3).captures[1]
    @test length(unique(m.captures[1] for m in eachmatch(r"x1=\"([\d.]+)\"", grid3))) == 1

    # Legend :best avoids the data: rising line -> top-right is busy, top-left is free
    fig6 = plot(1:10, 1:10; label = "rising")
    @test fig6.legend === :best
    svg6 = svgstring(fig6)
    legend_rect = match(r"<rect x=\"([\d.]+)\"[^>]*fill-opacity=\"0.85\"", svg6)
    @test parse(Float64, legend_rect.captures[1]) < 100

    # Matrix input: one series per column, row-matrix labels
    fig4 = plot(rand(10, 3); label = ["a" "b" "c"])
    @test length(fig4.series) == 3
    @test fig4.series[2].label == "b"

    # Function plotting
    fig5 = plot(exp, 0, 1; n = 20)
    @test length(fig5.series[1].x) == 20

    # Errors
    @test_logs (:warn,) plot([1, 2], [1, 2]; foo = 1)               # unknown keyword: warned, ignored
    @test_throws DimensionMismatch plot([1, 2, 3], [1, 2])

    path = tempname() * ".svg"
    savefig(fig, path)
    @test isfile(path)
end

@testset "3D" begin
    xs = range(-2, 2; length = 11)
    ys = range(-1, 1; length = 6)
    fig = surface(xs, ys, (x, y) -> x^2 - y^2; title = "Saddle", zlabel = "z")
    svg = svgstring(fig)
    @test count("<polygon", svg) == 3 + 10 * 5          # 3 back panes + quads
    @test occursin(r"<polygon points=\"[^\"]+\" fill=\"#[0-9a-f]{6}\"/>", svg)   # colormap fills

    t = 0:0.1:10
    fig2 = plot(cos.(t), sin.(t), t; label = "helix")
    @test count("<polyline", svgstring(fig2)) == 1
    @test_throws ErrorException plot!(fig2, [1, 2], [1, 2])          # no 2D/3D mixing

    @test_throws DimensionMismatch surface(1:3, 1:4, zeros(3, 4))   # z must be 4×3

    fig3 = wireframe(xs, ys, (x, y) -> x * y)
    @test count("<polyline", svgstring(fig3)) == length(ys) + length(xs)

    fig4 = scatter(randn(20), randn(20), randn(20); camera = (30, 20))
    @test fig4.camera == (30.0, 20.0)
    @test count("<circle", svgstring(fig4)) == 20
end

@testset "2D extras" begin
    # Histogram: bins closed on the left, last bin also on the right
    edges, counts = Trazo.hist_counts([0.0, 0.5, 1.0, 1.0, 2.0], [0, 1, 2])
    @test counts == [2.0, 3.0]
    fig = histogram(randn(500); normalize = true)
    s = fig.series[1]
    @test sum(s.y .* Trazo.barwidth(s)) ≈ 1.0

    # Log ticks
    @test Trazo.logticks(0.0, 3.0)[2] == ["10⁰", "10¹", "10²", "10³"]
    @test Trazo.logticks(0.0, 1.0)[2] == ["1", "2", "5", "10"]
    fig = plot(1:10, 2.0 .^ (1:10); yscale = :log10)
    @test occursin("10³", svgstring(fig))

    # Reference lines and annotations
    fig = plot([1, 2], [1, 2])
    hline!(fig, 1.5; label = "h")
    vline!(fig, [1.2, 1.8])
    annotate!(fig, 1.5, 1.5, "hello <x>")
    svg = svgstring(fig)
    @test count(s -> s.kind === :vline, fig.series) == 1
    @test occursin("hello &lt;x&gt;", svg)

    # Steps: 3 points + 2 corners
    fig = plot([1, 2, 3], [1, 2, 1]; steps = :post)
    pts = match(r"<polyline points=\"([^\"]+)\"", svgstring(fig)).captures[1]
    @test length(split(pts)) == 5

    # Bands and error bars
    fig = plot(1:5, 1:5; ribbon = 0.5)
    @test fig.series[1].bandlo == collect(1:5) .- 0.5
    @test occursin("fill-opacity=\"0.3\"", svgstring(fig))
    fig = scatter(1:3, [1, 2, 3]; yerror = [0.1, 0.2, 0.3])
    yr = Trazo.data_limits(fig)[2]
    @test yr[1] ≈ 0.9 && yr[2] ≈ 3.3

    # Grouped, stacked and horizontal bars
    fig = bar(["a", "b"], [1 2; 3 4]; bar_position = :dodge)
    @test fig.series[1].x ≈ [0.8, 1.8]
    @test fig.series[1].barwidth ≈ 0.4
    fig = bar(["a", "b"], [1 2; 3 4]; bar_position = :stack)
    @test fig.series[2].base == [1.0, 3.0]
    @test fig.series[2].y == [3.0, 7.0]
    fig = bar(["a", "b", "c"], [3, 1, 2]; orientation = :horizontal)
    @test fig.yticklabels == ["a", "b", "c"]
    @test fig.xticklabels === nothing
    @test occursin(">b</text>", svgstring(fig))

    # Heatmap with colorbar
    fig = heatmap(1:4, 1:3, reshape(1.0:12.0, 3, 4))
    svg = svgstring(fig)
    @test count("<rect", svg) >= 12
    @test occursin("linearGradient", svg)
    fig = heatmap(1:4, 1:3, reshape(1.0:12.0, 3, 4); colorbar = false)
    @test !occursin("linearGradient", svgstring(fig))

    # Contour: circle of radius sqrt(0.5); linear interpolation stays close to it
    g = collect(-1.0:0.5:1.0)
    Z = [x^2 + y^2 for y in g, x in g]
    segs = Trazo.contour_segments(g, g, Z, 0.5)
    @test !isempty(segs)
    @test all(0.6 < hypot(s[1], s[2]) < 0.75 for s in segs)
    fig = contour(g, g, Z; levels = [0.5])
    @test count("<path", svgstring(fig)) == 1
end

@testset "advanced" begin
    # Statistics helpers
    q1, med, q3, wlo, whi, out = Trazo.box_stats([1.0, 2.0, 3.0, 4.0, 5.0, 100.0])
    @test med ≈ 3.5
    @test out == [100.0]
    @test whi == 5.0
    ys, dens = Trazo.kde_curve([0.0, 0.1, -0.1, 0.05])
    @test length(ys) == 80 && all(>(0), dens)

    # Boxplot and violin: one series per group, categorical x
    fig = boxplot(["a", "b"], [[1, 2, 3, 4], [2, 3, 4, 10]])
    @test length(fig.series) == 2
    @test fig.xticklabels == ["a", "b"]
    @test occursin("<circle", svgstring(fig))           # outlier 10
    fig = violin(randn(50, 3))
    @test length(fig.series) == 3
    @test count("<polygon", svgstring(fig)) == 3

    # Quiver: both call forms
    fig = quiver([0, 1], [0, 1]; quiver = ([1, 0], [0, 1]))
    @test fig.series[1].u == [1.0, 0.0]
    fig = quiver([0 1; 0 1], [0 0; 1 1], 0.5, 0.5)
    @test length(fig.series[1].x) == 4
    @test count("<polygon", svgstring(fig)) == 4

    # Polar
    θ = range(0, 2π; length = 50)
    fig = polar(θ, ones(50))
    @test fig.polar
    svg = svgstring(fig)
    @test occursin("90°", svg)
    @test occursin("<circle", svg)

    # Twin axis: shared x, right-hand labels, saving either figure gives the same SVG
    fig = plot(1:5, [1, 2, 3, 4, 5]; label = "a")
    ax2 = twinx(fig)
    @test current() === ax2
    plot!(ax2, 1:5, [100, 300, 200, 500, 400]; label = "b", ylabel = "right")
    noid(s) = replace(s, r"trazo-[a-z]+-\d+" => "id")
    @test noid(svgstring(fig)) == noid(svgstring(ax2))
    svg = svgstring(fig)
    @test occursin("text-anchor=\"start\"", svg)
    @test occursin(">right</text>", svg)
    @test occursin(">500</text>", svg)
    @test twinx(fig) === ax2

    # Legend outside: the plot area shrinks
    w(fig) = parse(Float64, match(r"<rect x=\"[\d.]+\" y=\"[\d.]+\" width=\"([\d.]+)\"[^>]*fill=\"none\" stroke=\"#333333\"", svgstring(fig))[1])
    a = plot(1:3, [1, 2, 3]; label = "a long legend label")
    b = plot(1:3, [1, 2, 3]; label = "a long legend label", legend = :outerright)
    @test w(b) < w(a)

    # Subplots
    g = plot(plot(1:3, [1, 2, 3]), scatter(1:3, [3, 2, 1]), bar([1, 2]))
    @test g isa Trazo.PlotGrid
    @test (g.rows, g.cols) == (2, 2)
    svg = svgstring(g)
    @test count("<g transform=\"translate(", svg) == 3
    @test count("<svg", svg) == 1
    g = plot(plot(1:3, [1, 2, 3]), plot(1:3, [3, 2, 1]); layout = (1, 2), size = (800, 300))
    @test (g.width, g.height) == (800, 300)
    @test_throws ErrorException plot(plot(1:2, [1, 2]), plot(1:2, [1, 2]), plot(1:2, [1, 2]); layout = (1, 2))
end

@testset "Plots compatibility" begin
    # Empty figure filled in a loop
    p = plot(; title = "loop")
    for k in 1:3
        plot!(p, 1:5, k .* (1:5); label = "k=$k")
    end
    @test length(p.series) == 3
    @test p.title == "loop"

    # Attribute aliases and setters
    fig = plot(1:3, [1, 2, 3]; w = 3, lc = :red, lab = "a", linestyle = :dashed)
    s = fig.series[1]
    @test (s.lw, s.color, s.label, s.ls) == (3.0, "red", "a", :dash)
    fig = plot(1:3, [1, 2, 3]; label = false)
    @test fig.series[1].label == ""
    title!(fig, "T"); xlabel!(fig, "X"); ylabel!(fig, "Y"); xlims!(fig, 0, 4); ylims!(fig, (0, 5))
    @test (fig.title, fig.xlabel, fig.ylabel) == ("T", "X", "Y")
    @test fig.xlims == (0.0, 4.0) && fig.ylims == (0.0, 5.0)
    plot!(fig; legend = :right, xlim = (1, 3))
    @test fig.legend === :topright && fig.xlims == (1.0, 3.0)

    # Magic tuples and Plots marker names
    fig = scatter(1:3, [1, 2, 3]; marker = (:rect, 6, 0.5, :green))
    s = fig.series[1]
    @test (s.marker, s.ms, s.alpha, s.color) == (:square, 6.0, 0.5, "green")
    fig = plot(1:3, [1, 2, 3]; line = (2, :dot, :blue))
    @test (fig.series[1].lw, fig.series[1].ls, fig.series[1].color) == (2.0, :dot, "blue")
    for m in (:dtriangle, :hexagon, :star5, :xcross, :+)
        @test occursin("<svg", svgstring(scatter(1:3, [1, 2, 3]; m = m)))
    end

    # seriestype
    @test plot(1:3, [1, 2, 3]; seriestype = :scatter).series[1].marker === :circle
    @test plot(1:3, [1, 2, 3]; st = :steppost).series[1].steps === :post
    @test plot(1:3, [1, 2, 3]; seriestype = :bar).series[1].kind === :bar

    # Functions and vectors of vectors
    @test length(plot(sin, 0:0.1:1).series[1].x) == 11
    @test length(plot([sin, cos], 0, 1).series) == 2
    fig = plot([[1, 2, 3], [4, 5]]; label = ["a", "b"])
    @test length(fig.series) == 2 && fig.series[2].x == [1.0, 2.0] && fig.series[2].label == "b"

    # group
    fig = scatter([1, 2, 3, 4], [1, 2, 3, 4]; group = ["a", "b", "a", "b"])
    @test [s.label for s in fig.series] == ["a", "b"]
    @test fig.series[1].x == [1.0, 3.0]

    # Ticks, rotation and aspect ratio
    fig = plot(0:10, 0:10; xticks = 0:5:10, yticks = ([0, 10], ["low", "high"]))
    svg = svgstring(fig)
    @test occursin(">high</text>", svg) && occursin(">5</text>", svg) && !occursin(">8</text>", svg)
    @test plot(1:3, [1, 2, 3]; xticks = false).xticks == (Float64[], String[])
    fig = bar(["alpha", "beta", "gamma"], [1, 2, 3]; xrotation = 45)
    @test occursin("rotate(-45)", svgstring(fig))
    fig = plot([0, 2], [0, 1]; aspect_ratio = :equal, size = (600, 600))
    m = match(r"<rect x=\"[\d.]+\" y=\"[\d.]+\" width=\"([\d.]+)\" height=\"([\d.]+)\"[^>]*fill=\"none\" stroke=\"#333333\"", svgstring(fig))
    w, h = parse.(Float64, m.captures)
    # padded data spans: x 0..2 ± 2 % -> 2.08, y 0..1 ± 5 % -> 1.1; equal scales give w/h = 2.08/1.1
    @test isapprox(w / h, 2.08 / 1.1; rtol = 0.02)

    # Histogram normalisation modes and annotate forms
    fig = histogram([1, 2, 2, 3, 3, 3]; bins = [0.5, 1.5, 2.5, 3.5], normalize = :probability)
    @test fig.series[1].y ≈ [1, 2, 3] ./ 6
    fig = plot(1:3, [1, 2, 3])
    annotate!(fig, [(1, 1, "a"), (2, 2, "b")])
    annotate!(fig, (3, 3, "c"))
    @test length(fig.annotations) == 3

    # Colormap names, layout as a number of panels, 3D names, unknown keywords
    @test heatmap(rand(3, 3); c = :viridis).series[1].color == ""
    g = plot(plot(1:2, [1, 2]), plot(1:2, [1, 2]), plot(1:2, [1, 2]); layout = 3)
    @test (g.rows, g.cols) == (2, 2)
    @test Trazo.is3d(plot3d([0, 1], [0, 1], [0, 1]).series[1])
    @test_logs (:warn,) plot(1:3, [1, 2, 3]; framestyle = :box)
    @test_throws ErrorException savefig(plot(1:2, [1, 2]), tempname() * ".png")
end

@testset "hover" begin
    layer(svg) = [m[1] for m in eachmatch(r"data-series='([^']*)'", svg)]

    # On by default; opt out per figure or for the session
    fig = plot([1, 2, 3], [0.5, NaN, 1.5]; label = "a's \"<b>\"")
    svg = svgstring(fig)
    @test occursin("onmousemove=", svg) && !occursin("<script", svg)
    data = only(layer(svg))
    @test occursin("(1, 0.5)\"]", data) && occursin("(3, 1.5)\"]", data)
    @test !occursin("NaN", data)
    @test occursin("a&#39;s \\\"&lt;b>\\\"", data)
    @test showable("text/html", fig)
    plot!(fig; hover = false)
    @test !occursin("hover", svgstring(fig)) && !occursin("onmouse", svgstring(fig))
    @test !showable("text/html", fig) && showable("image/svg+xml", fig)
    Trazo.HOVER[] = false
    @test !showable("text/html", plot(1:2, 1:2))
    @test showable("text/html", plot(1:2, 1:2; hover = true))
    @test showable("text/html", plot!(plot(1:2, 1:2); hover = true))
    Trazo.HOVER[] = true

    # Points outside the axis limits are left out
    @test !occursin("(9, 9)", only(layer(svgstring(plot(1:9, 1:9; xlims = (0, 5))))))

    # Stacked bars report the segment, dodged and horizontal bars their category
    data = only(layer(svgstring(bar(["p", "q"], [1 2; 3 4]; bar_position = :stack))))
    @test occursin("(q, 4)", data) && !occursin("7)", data)
    @test occursin("(q, 4)", only(layer(svgstring(bar(["p", "q"], [1 2; 3 4]; bar_position = :dodge)))))
    @test occursin("(3, q)", only(layer(svgstring(bar(["p", "q"], [1, 3]; orientation = :horizontal)))))

    # Number text: resolution follows the axis range
    @test Trazo.hover_text(1234567.0, (0.0, 2e6), :identity, nothing) == "1234567"
    @test Trazo.hover_text(0.1 + 0.2, (0.0, 1.0), :identity, nothing) == "0.3"
    @test Trazo.hover_text(1.5e-7, (-5.0, 5.0), :log10, nothing) == "1.5e−7"

    # Twin axis, polar, one layer per panel, nothing in 3D
    fig = plot(1:2, [1, 2])
    plot!(twinx(fig), 1:2, [100, 300])
    @test occursin("(2, 300)", only(layer(svgstring(fig))))
    @test occursin("(90°, 2)", only(layer(svgstring(polar([0, π / 2], [1, 2])))))
    g = plot(plot(1:2, 1:2), plot(1:2, 1:2; hover = false), plot(1:2, 1:2))
    @test length(layer(svgstring(g))) == 2 && showable("text/html", g)
    @test !occursin("hover", svgstring(surface(1:3, 1:3, rand(3, 3))))

    # Per series: off for one series only, and off for the whole figure
    fig = plot(1:2, 1:2; label = "data")
    plot!(fig, 1:2, 2:3; label = "fit", hover = false)
    data = only(layer(svgstring(fig)))
    @test occursin("data", data) && !occursin("fit", data)
    data = only(layer(svgstring(plot(1:2, [1 2; 3 4]; label = ["p" "q"], hover = [false true]))))
    @test !occursin("\"p\"", data) && occursin("\"q\"", data)
    fig = plot(1:2, 1:2; hover = false)
    plot!(twinx(fig), 1:2, 3:4)
    @test occursin("(2, 4)", only(layer(svgstring(fig))))
    @test isempty(layer(svgstring(plot!(fig; hover = false))))

    # Custom text, with the coordinates where there is none
    texts(args...; kw...) = [m[1] for m in eachmatch(r",\"([^\"]*)\"[,\]]", only(layer(svgstring(scatter(args...; kw...)))))]
    @test texts(1:3, 1:3; hover = ["a, b", nothing, "c\nd"]) == ["a, b", "(2, 2)", "c\\nd"]
    @test texts(1:2, 1:2; hover = "all") == ["all", "all"]
    @test texts(1:3, [1, NaN, 3]; hover = ["a", "b", "c"]) == ["a", "c"]       # stays aligned
    @test texts(1:2, [1 2; 3 4]; hover = ["a", "b"]) == ["a", "b", "a", "b"]
    @test texts(1:2, [1 2; 3 4]; hover = ["a" "c"; "b" "d"]) == ["a", "b", "c", "d"]
    @test texts(1:2, [[1, 2], [3, 4]]; hover = [["a", "b"], ["c", "d"]]) == ["a", "b", "c", "d"]
    @test texts(1:4, 1:4; group = [1, 2, 1, 2], hover = ["a", "b", "c", "d"]) == ["a", "c", "b", "d"]
    @test occursin("\"top\"", only(layer(svgstring(bar(["p", "q"], [1, 2]; hover = ["top", "low"])))))
    @test occursin("\"east\"", only(layer(svgstring(polar([0, 1], [1, 2]; hover = ["east", "x"])))))
    @test_throws DimensionMismatch scatter(1:3, 1:3; hover = ["a", "b"])
end
