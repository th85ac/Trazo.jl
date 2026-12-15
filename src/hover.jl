# Hover tooltips. Each panel ends with an empty <g class="trazo-hover"> that carries its data
# points as JSON; a handler on the <svg> element finds the point nearest to the cursor and
# draws the tooltip there. The code is an event attribute, not a <script>, because browsers
# ignore scripts in markup that a notebook inserts into its page. Where no code runs
# (<img>, Typst, Inkscape, ...) the plot simply looks as it does without tooltips.

# `Trazo.HOVER[] = false` turns tooltips off for the session, except where a figure or
# series asks for them
const HOVER = Ref(true)

const HOVER_KINDS = (:line, :scatter, :bar)
const HOVER_CLEAR = "for (const g of this.querySelectorAll('.trazo-hover')) g.textContent = '';"

# A point is [X, Y, text]; bars append their rectangle (x0, y0, x1, y1) and react
# anywhere inside it, at an effective distance of 10 px so that points drawn on top win.
# (No // comments here: XML turns the newlines of an attribute into spaces.)
const HOVER_JS = HOVER_CLEAR * """

let best = 400, hit = null;
for (const g of this.querySelectorAll('.trazo-hover')) {
  g.trazo = g.trazo || JSON.parse(g.dataset.series);
  const m = new DOMPoint(event.clientX, event.clientY).matrixTransform(g.getScreenCTM().inverse());
  for (const s of g.trazo) for (const p of s.points) {
    const [X, Y, , x0 = X, y0 = Y, x1 = X, y1 = Y] = p;
    const dx = Math.max(x0 - m.x, 0, m.x - x1), dy = Math.max(y0 - m.y, 0, m.y - y1);
    const d = Math.max(dx * dx + dy * dy, p.length > 3 ? 100 : 0);
    if (d <= best) { best = d; hit = [g, s, p]; }
  }
}
if (hit) {
  const [g, s, p] = hit, W = +g.dataset.width, H = +g.dataset.height;
  const add = (tag, attrs, text) => {
    const e = document.createElementNS('http://www.w3.org/2000/svg', tag);
    for (const k in attrs) e.setAttribute(k, attrs[k]);
    if (text) e.textContent = text;
    return g.appendChild(e);
  };
  add('circle', {cx: p[0], cy: p[1], r: 5, fill: 'none', stroke: s.color, 'stroke-width': 2});
  const box = add('rect', {rx: 3, fill: 'white', 'fill-opacity': 0.95, stroke: s.color});
  const lines = [s.label, ...p[2].split('\\n')].filter(Boolean).map(t => add('text', {}, t));
  const size = lines.map(t => t.getBBox()), h = size[0].height;
  const indent = i => s.label && i == 0 ? 13 : 0;
  const w = Math.max(...size.map((b, i) => b.width + indent(i))) + 12, tall = h * lines.length + 8;
  const x = Math.max(0, p[0] + 10 + w > W ? p[0] - 10 - w : p[0] + 10);
  const y = Math.max(0, Math.min(H - tall, p[1] - tall / 2));
  const place = (e, a) => { for (const k in a) e.setAttribute(k, a[k]); };
  place(box, {x: x, y: y, width: w, height: tall});
  lines.forEach((t, i) => place(t, {x: x + 6 + indent(i), y: y + 4 + h * (i + 0.8)}));
  if (s.label) add('rect', {x: x + 6, y: y + h / 2, width: 8, height: 8, fill: s.color});
}"""

ishoverable(s::Series) = s.kind in HOVER_KINDS &&
    (s.kind === :bar || s.marker !== :none || (s.kind === :line && s.ls !== :none))

# Whether series s of fig gets tooltips. `false` on the figure (or on the parent of a twin)
# wins; then the setting of the series, of the figure, and the session default
function hovers(fig::Figure, s::Series)
    ishoverable(s) || return false
    parent = fig.parent === nothing ? nothing : fig.parent.hover
    (fig.hover === false || parent === false) && return false
    s.hover === nothing || return s.hover !== false
    return something(fig.hover, parent, HOVER[])
end

hashover(fig::Figure) = !any(is3d, fig.series) &&
    (any(s -> hovers(fig, s), fig.series) || (fig.twin !== nothing && hashover(fig.twin)))

# Event attributes for the <svg> element
hover_attrs(figs) = any(hashover, figs) ?
    " onmousemove=\"$(xmlesc(HOVER_JS))\" onmouseleave=\"$(xmlesc(HOVER_CLEAR))\"" : ""

json(s::AbstractString) =
    "\"" * replace(s, "\\" => "\\\\", "\"" => "\\\"", "\n" => "\\n",
                   r"[\x00-\x1f]" => " ") * "\""

# Text for a value on an axis: its category, or the number rounded to about 1/10000 of
# the axis range (of the value itself on a log axis)
function hover_text(v::Float64, lims, scale::Symbol, categories)
    if categories !== nothing
        k = round(Int, v)                        # dodged bars sit beside the category position
        return k in eachindex(categories) ? categories[k] : ""
    end
    range = scale === :log10 ? abs(v) : lims[2] - lims[1]
    r = round(v; digits = clamp(4 - floor(Int, log10(range)), 0, 300))
    return replace(r == trunc(r) && abs(r) < 1e15 ? string(trunc(Int, r)) : string(r), "-" => "−")
end

# JSON for one series; `points` holds the JSON of each point
hover_series(s::Series, c::String, points) =
    "{\"label\":$(json(s.label)),\"color\":$(json(c)),\"points\":[" * join(points, ",") * "]}"

# JSON for point i at pixel (X, Y): its own text if it has any, otherwise the coordinates
function hover_point(s::Series, i::Int, X, Y, tx::String, ty::String, rect::String = "")
    own = s.hover isa Vector{String} ? s.hover[i] : ""
    return "[$(f2(X)),$(f2(Y)),$(json(isempty(own) ? "($tx, $ty)" : own))$rect]"
end

# Points of a 2D series that lie inside the plot area; xtext, ytext: value -> tooltip text
function hover_points(s::Series, sx, sy, box, xtext, ytext)
    px0, px1, py0, py1 = box
    points = String[]
    for i in eachindex(s.x)
        if s.kind === :bar
            r = bar_rect(s, i, sx, sy, box)
            r === nothing && continue
            x0, x1 = max(r[1], px0), min(r[2], px1)
            y0, y1 = max(r[3], py0), min(r[4], py1)
            (x0 <= x1 && y0 <= y1) || continue
            v = isempty(s.base) ? s.y[i] : s.y[i] - s.base[i]        # height of a stacked segment
            X, Y = s.horizontal ? (sx(s.y[i]), (y0 + y1) / 2) : ((x0 + x1) / 2, sy(s.y[i]))
            X, Y = clamp(X, px0, px1), clamp(Y, py0, py1)
            tx, ty = s.horizontal ? (xtext(v), ytext(s.x[i])) : (xtext(s.x[i]), ytext(v))
            rect = "," * join(f2.((x0, y0, x1, y1)), ",")
        else
            X, Y = sx(s.x[i]), sy(s.y[i])
            (px0 - 0.5 <= X <= px1 + 0.5 && py0 - 0.5 <= Y <= py1 + 0.5) || continue
            tx, ty = xtext(s.x[i]), ytext(s.y[i])
            rect = ""
        end
        push!(points, hover_point(s, i, X, Y, tx, ty, rect))
    end
    return points
end

# The hover layer of a W × H panel
function draw_hover(io::IO, series::Vector{String}, W::Real, H::Real)
    isempty(series) && return nothing
    # Single-quoted attribute: the JSON quotes need no escaping, which keeps the file smaller
    data = replace(join(series, ","), "&" => "&amp;", "<" => "&lt;", "'" => "&#39;")
    println(io, "<g class=\"trazo-hover\" pointer-events=\"none\" data-width=\"$(f2(W))\" ",
            "data-height=\"$(f2(H))\" data-series='[", data, "]'></g>")
    return nothing
end
