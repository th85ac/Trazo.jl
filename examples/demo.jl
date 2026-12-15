# Run from the package folder:  julia --project=. examples/demo.jl
using Trazo

outdir = joinpath(@__DIR__, "out")
mkpath(outdir)

# 1. Lines, styles and legend
x = range(0, 2π; length = 200)
fig = plot(x, sin.(x); label = "sin(x)", lw = 2,
           title = "Trigonometric functions", xlabel = "x (rad)", ylabel = "value")
plot!(fig, x, cos.(x); label = "cos(x)", ls = :dash, lw = 2)
plot!(fig, x, 0.5 .* sin.(2 .* x); label = "0.5 sin(2x)", ls = :dot, lw = 2)
savefig(fig, joinpath(outdir, "lines.svg"))

# 2. Scatter
n = 300
xs = randn(n)
ys = 0.6 .* xs .+ 0.5 .* randn(n)
fig = scatter(xs, ys; alpha = 0.6, ms = 3, label = "samples",
              title = "Scatter", xlabel = "X", ylabel = "Y")
plot!(fig, [-3, 3], [-1.8, 1.8]; color = :black, lw = 1.5, label = "y = 0.6x")
savefig(fig, joinpath(outdir, "scatter.svg"))

# 3. Categorical bars
fig = bar(["Jan", "Feb", "Mar", "Apr", "May", "Jun"], [12, 18, 9, 22, 17, 25];
          title = "Monthly sales", ylabel = "units", color = "#4C72B0")
savefig(fig, joinpath(outdir, "bars.svg"))

# 4. Function, markers and missing data
y = [1.0, 1.8, 2.9, NaN, 4.2, 5.1, 5.8, 7.2]
fig = plot(1:8, y; marker = :circle, label = "with gap", title = "Data with NaN")
plot!(fig, t -> 0.9t, 1, 8; label = "fit", ls = :dash)
savefig(fig, joinpath(outdir, "gaps.svg"))


# 5. 3D surface
sinc3(x, y) = (r = hypot(x, y); r == 0 ? 1.0 : sin(r) / r)
xg = range(-3, 3; length = 40)
yg = range(-3, 3; length = 40)
fig = surface(xg, yg, sinc3;
              title = "sin(r)/r", xlabel = "x", ylabel = "y", zlabel = "z")
savefig(fig, joinpath(outdir, "surface.svg"))

# 6. 3D curve and wireframe
t = range(0, 6π; length = 400)
fig = plot(cos.(t), sin.(t), t ./ (6π); label = "helix", lw = 2,
           title = "Helix", xlabel = "x", ylabel = "y", zlabel = "z", camera = (-50, 25))
savefig(fig, joinpath(outdir, "helix.svg"))

fig = wireframe(range(-1, 1; length = 15), range(-1, 1; length = 15), (x, y) -> x^2 - y^2;
                title = "Hyperbolic paraboloid", camera = (-35, 30))
savefig(fig, joinpath(outdir, "wireframe.svg"))

# 7. Same function as a coloured surface
fig = surface(range(-1, 1; length = 15), range(-1, 1; length = 15), (x, y) -> x^2 - y^2;
              title = "Hyperbolic paraboloid", camera = (-35, 30))
savefig(fig, joinpath(outdir, "paraboloid_surface.svg"))


# 8. Histogram with a density curve, a reference line and an annotation
data = randn(1000)
fig = histogram(data; normalize = true, alpha = 0.7, label = "samples",
                title = "Histogram", xlabel = "x", ylabel = "density")
plot!(fig, x -> exp(-x^2 / 2) / sqrt(2π), -4, 4; lw = 2, color = :black, label = "N(0, 1)")
vline!(fig, 0; ls = :dash, color = :gray)
annotate!(fig, 2.2, 0.3, "mean = 0"; halign = :left)
savefig(fig, joinpath(outdir, "histogram.svg"))

# 9. Log scale, error bars and a reference line
n = 1:10
fig = plot(n, 2.0 .^ n; marker = :circle, yscale = :log10, label = "2ⁿ",
           title = "Log scale", xlabel = "n")
scatter!(fig, n, 1.5 .* 2.0 .^ n; yerror = 0.3 .* 2.0 .^ n, label = "measured")
hline!(fig, 100; ls = :dot, color = :gray, label = "threshold")
savefig(fig, joinpath(outdir, "logscale.svg"))

# 10. Ribbon, fillrange and steps
xr = range(0, 10; length = 100)
fig = plot(xr, sin.(xr) .+ 0.1 .* xr; ribbon = 0.3, lw = 2, label = "mean ± 0.3",
           title = "Bands and steps", legend = :outertopright)
plot!(fig, xr, 0.5 .* cos.(xr) .- 1.5; fillrange = -2.5, label = "fillrange")
plot!(fig, 0:10, [0.3 * mod(i, 3) + 2 for i in 0:10]; steps = :post, label = "steps")
savefig(fig, joinpath(outdir, "bands_steps.svg"))

# 11. Grouped, stacked and horizontal bars
quarters = ["Q1", "Q2", "Q3", "Q4"]
sales = [12 8 5; 15 9 7; 11 12 6; 18 10 9]
fig = bar(quarters, sales; bar_position = :dodge, label = ["North" "South" "East"],
          title = "Grouped bars", ylabel = "units")
savefig(fig, joinpath(outdir, "bars_grouped.svg"))
fig = bar(quarters, sales; bar_position = :stack, label = ["North" "South" "East"],
          title = "Stacked bars", ylabel = "units")
savefig(fig, joinpath(outdir, "bars_stacked.svg"))
fig = bar(["Julia", "Python", "R", "C++"], [42, 35, 18, 27]; orientation = :horizontal,
          title = "Horizontal bars", xlabel = "score")
savefig(fig, joinpath(outdir, "bars_horizontal.svg"))

# 12. Heatmap and contour
xh = range(-3, 3; length = 60)
yh = range(-2, 2; length = 40)
bumps(x, y) = exp(-(x - 1)^2 - y^2) - 0.8 * exp(-(x + 1)^2 - 2y^2)
fig = heatmap(xh, yh, bumps; title = "Heatmap", xlabel = "x", ylabel = "y")
savefig(fig, joinpath(outdir, "heatmap.svg"))
fig = contour(xh, yh, bumps; levels = 12, title = "Contour", xlabel = "x", ylabel = "y")
savefig(fig, joinpath(outdir, "contour.svg"))
fig = heatmap(xh, yh, bumps; title = "Heatmap with contour lines")
contour!(fig, xh, yh, bumps; color = :white, lw = 0.8)
savefig(fig, joinpath(outdir, "heatmap_contour.svg"))

# 13. Boxplots and violins
grp(m, sd, n) = m .+ sd .* randn(n)
data = [grp(5, 1, 80), grp(6.5, 1.5, 80), vcat(grp(4, 0.6, 70), [8.5, 9.0, 0.5]), grp(7, 0.8, 80)]
fig = boxplot(["A", "B", "C", "D"], data; title = "Boxplot", ylabel = "value", legend = false)
savefig(fig, joinpath(outdir, "boxplot.svg"))
bimodal = vcat(grp(3, 0.6, 120), grp(6, 0.8, 80))
fig = violin(["normal", "wide", "bimodal"], [grp(5, 1, 200), grp(5, 2, 200), bimodal];
             title = "Violin", ylabel = "value", legend = false)
savefig(fig, joinpath(outdir, "violin.svg"))

# 14. Vector field
xq = repeat(range(-2, 2; length = 11)', 11)
yq = repeat(range(-2, 2; length = 11), 1, 11)
fig = quiver(xq, yq; quiver = (-0.15 .* yq, 0.15 .* xq), title = "Vector field (rotation)",
             xlabel = "x", ylabel = "y", size = (500, 480))
savefig(fig, joinpath(outdir, "quiver.svg"))

# 15. Polar plots
θ = range(0, 2π; length = 400)
fig = polar(θ, 1 .+ 0.5 .* cos.(4θ); label = "1 + cos(4θ)/2", lw = 2, title = "Polar")
polar!(fig, θ, 0.4 .+ θ ./ 2π; label = "spiral")
savefig(fig, joinpath(outdir, "polar.svg"))

# 16. Secondary y axis
months = 1:12
temp = [8, 9, 12, 14, 18, 22, 25, 25, 21, 16, 11, 8]
rain = [60, 50, 45, 50, 45, 25, 10, 15, 35, 70, 80, 70]
fig = bar(months, rain; label = "rain", alpha = 0.6, ylabel = "rain (mm)",
          title = "Twin axis", xlabel = "month")
ax2 = twinx(fig)
plot!(ax2, months, temp; marker = :circle, lw = 2, label = "temperature",
      ylabel = "temperature (°C)", color = "#d62728")
savefig(fig, joinpath(outdir, "twin_axis.svg"))

# 17. Legend outside the plot
xo = range(0, 2π; length = 200)
fig = plot(xo, [sin.(xo) cos.(xo) sin.(2xo) cos.(2xo)];
           label = ["sin x" "cos x" "sin 2x" "cos 2x"], legend = :outerright,
           title = "Legend outside", size = (700, 400))
savefig(fig, joinpath(outdir, "legend_outside.svg"))

# 18. Subplots
f1 = plot(xo, sin.(xo); title = "sin", legend = false)
f2 = scatter(randn(100), randn(100); title = "scatter", legend = false)
f3 = histogram(randn(1000); title = "histogram", legend = false)
f4 = contour(xh, yh, bumps; title = "contour", colorbar = false)
panel = plot(f1, f2, f3, f4; layout = (2, 2), title = "Subplots")
savefig(panel, joinpath(outdir, "subplots.svg"))

# 19. Marker and line style catalogue
markers = (:circle, :square, :diamond, :utriangle, :x, :cross)
styles = (:solid, :dash, :dot, :dashdot, :solid, :dash)
xm = 1:10
fig = plot(xm, fill(6.0, 10); marker = markers[1], ls = styles[1], label = "$(markers[1]), $(styles[1])",
           title = "Markers and line styles", legend = :outerright, ylims = (0.3, 6.7),
           size = (700, 400))
for k in 2:6
    plot!(fig, xm, fill(7.0 - k, 10); marker = markers[k], ls = styles[k], ms = 5,
          label = "$(markers[k]), $(styles[k])")
end
savefig(fig, joinpath(outdir, "markers_styles.svg"))

# 20. Log-log axes
xl = 10.0 .^ range(0, 4; length = 30)
fig = plot(xl, xl; xscale = :log10, yscale = :log10, label = "x", lw = 2,
           title = "Power laws", xlabel = "x", ylabel = "y", legend = :topleft)
plot!(fig, xl, xl .^ 1.5; label = "x¹·⁵", lw = 2)
plot!(fig, xl, sqrt.(xl); label = "√x", lw = 2)
scatter!(fig, xl[1:3:end], 2 .* xl[1:3:end] .^ 1.5 .* (1 .+ 0.2 .* randn(10)); label = "data")
savefig(fig, joinpath(outdir, "loglog.svg"))

# 21. Normalised histogram with the theoretical density
sample = 1.5 .* randn(2000) .+ 3
fig = histogram(sample; bins = 30, normalize = true, alpha = 0.6, label = "sample",
                title = "Histogram and density", xlabel = "value", ylabel = "density")
npdf(x) = exp(-((x - 3) / 1.5)^2 / 2) / (1.5 * sqrt(2π))
plot!(fig, npdf, -3, 9; lw = 2, color = "#d62728", label = "N(3, 1.5²)")
savefig(fig, joinpath(outdir, "histogram_density.svg"))

# 22. Bars with error bars and value labels
cats5 = ["A", "B", "C", "D", "E"]
means = [4.2, 5.8, 3.1, 6.5, 5.0]
errs = [0.4, 0.6, 0.3, 0.8, 0.5]
fig = bar(cats5, means; yerror = errs, title = "Mean and standard error",
          ylabel = "score", color = "#59a14f", ylims = (0, 8.5))
for (i, (m, e)) in enumerate(zip(means, errs))
    annotate!(fig, i, m + e + 0.35, string(m); fontsize = 10)
end
savefig(fig, joinpath(outdir, "bars_errors.svg"))

# 23. Violins with boxplots inside
groups3 = ["control", "dose 1", "dose 2"]
vals = [randn(150) .+ 5, 1.3 .* randn(150) .+ 6, vcat(0.6 .* randn(100) .+ 4, 0.6 .* randn(60) .+ 7.5)]
fig = violin(groups3, vals; title = "Violin and boxplot", ylabel = "response", legend = false)
boxplot!(fig, groups3, vals; barwidth = 0.12, color = "#333333")
savefig(fig, joinpath(outdir, "violin_box.svg"))

# 24. Potential and its gradient field
xp = range(-2, 2; length = 60)
pot(x, y) = x * exp(-x^2 - y^2)
fig = contour(xp, xp, pot; levels = 14, title = "Potential and gradient",
              xlabel = "x", ylabel = "y", size = (560, 480))
xg2 = repeat(range(-1.8, 1.8; length = 13)', 13)
yg2 = repeat(range(-1.8, 1.8; length = 13), 1, 13)
gx = @. (1 - 2xg2^2) * exp(-xg2^2 - yg2^2)
gy = @. -2xg2 * yg2 * exp(-xg2^2 - yg2^2)
# Arrow length ∝ sqrt(|∇V|) so weak regions stay visible; longest arrow = 0.9 × grid spacing
gm = hypot.(gx, gy)
gmax = maximum(gm)
sc = @. 0.9 * 0.3 * sqrt(gm / gmax) / max(gm, 1e-12)
quiver!(fig, xg2, yg2; quiver = (sc .* gx, sc .* gy), color = "#444444", lw = 1)
savefig(fig, joinpath(outdir, "gradient_field.svg"))

# 25. Polar: rose and sampled points
θr = range(0, 2π; length = 600)
fig = polar(θr, abs.(cos.(3θr)); lw = 2, label = "|cos 3θ|", title = "Rose curve")
θs = range(0, 2π; length = 25)[1:end-1]
polar!(fig, θs, 0.6 .+ 0.1 .* randn(24); marker = :circle, ls = :none, label = "samples")
savefig(fig, joinpath(outdir, "polar_rose.svg"))

# 26. Time series with an event
days = 1:120
level = cumsum(randn(120)) .+ 20
fig = plot(days, level; ribbon = 1.5, lw = 1.5, label = "level ± 1.5",
           title = "Time series", xlabel = "day", ylabel = "level", xlims = (1, 120))
vline!(fig, 60; ls = :dash, color = :gray, label = "event")
hline!(fig, 20; ls = :dot, color = :gray, label = "baseline")
annotate!(fig, 62, maximum(level) + 1, "intervention"; halign = :left, fontsize = 10)
savefig(fig, joinpath(outdir, "timeseries.svg"))

# 27. 3D point cloud on a sphere
npts = 300
ϕ = acos.(2 .* rand(npts) .- 1)
λ = 2π .* rand(npts)
fig = scatter(sin.(ϕ) .* cos.(λ), sin.(ϕ) .* sin.(λ), cos.(ϕ); ms = 2.5, label = "points",
              title = "Points on a sphere", xlabel = "x", ylabel = "y", zlabel = "z")
τ = range(0, 2π; length = 200)
plot!(fig, cos.(τ), sin.(τ), zeros(200); lw = 2, color = "#d62728", label = "equator")
savefig(fig, joinpath(outdir, "sphere_points.svg"))

# 28. Functions with larger text
fig = plot(t -> exp(-0.3t) * cos(2t), 0, 12; lw = 2, label = "damped",
           title = "Damped oscillations", xlabel = "t", fontsize = 14, size = (700, 420))
plot!(fig, t -> exp(-0.3t), 0, 12; ls = :dash, color = :gray, label = "envelope")
plot!(fig, t -> -exp(-0.3t), 0, 12; ls = :dash, color = :gray, label = "")
plot!(fig, t -> exp(-0.1t) * cos(2t), 0, 12; ls = :dashdot, lw = 1.5, label = "light damping")
savefig(fig, joinpath(outdir, "damped.svg"))

# 29. Subplots mixing plot types
s1 = polar(θr, abs.(sin.(2θr)); title = "polar", legend = false)
s2 = bar(1:12, rain; title = "twin axis", legend = false, alpha = 0.6)
plot!(twinx(s2), 1:12, temp; color = "#d62728", marker = :circle)
s3 = boxplot(["a", "b", "c"], [randn(50), randn(50) .+ 1, 2 .* randn(50)]; title = "boxplot",
             legend = false)
s4 = surface(xg, yg, sinc3; title = "surface", colorbar = false)
panel = plot(s1, s2, s3, s4; layout = (2, 2), title = "Mixed panel", size = (1000, 750))
savefig(panel, joinpath(outdir, "mixed_panel.svg"))

# 30. Tooltips (open the SVG in a browser): coordinates, none for one series, custom text
h1 = bar(["a", "b", "c"], [3 5; 4 2; 6 1]; bar_position = :stack, label = ["first" "second"])
h2 = plot(x, sin.(x); marker = :circle, ms = 2, label = "sin(x)", title = "two curves with, one without")
plot!(h2, x, cos.(x); label = "cos(x)")
plot!(h2, x, 0.5 .* sin.(2 .* x); ls = :dash, color = :gray, label = "no tooltips", hover = false)
h3 = scatter([2.2, 8.9, 0.6], [0.8, 1.4, 3.6]; title = "custom text", hover = ["Paris", "Rome", "Oslo"])
savefig(plot(h1, h2, h3; layout = (1, 3)), joinpath(outdir, "hover.svg"))

println("SVGs written to ", outdir)
