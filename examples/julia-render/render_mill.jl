# Render the vertical sand mill through the Julia binding: front + isometric PNGs
# and a real 3D export (GLB, plus OBJ as a text fallback).
#
#   SCULTA_BIN=target/release/sculta julia --project=julia examples/julia-render/render_mill.jl
#
# Multi-part scenes need `eval_pipe(...; scene=true, ...)`; `render_png` has no
# `scene` keyword and only renders single-part scripts.

using Sculta

const HERE = @__DIR__
const SOURCE = joinpath(HERE, "vertical_sand_mill.sculta")

code = read(SOURCE, String)

for (view, name) in (("front", "vertical_sand_mill_front.png"),
                     ("iso", "vertical_sand_mill_iso.png"),
                     ("right", "vertical_sand_mill_right.png"),
                     ("back", "vertical_sand_mill_back.png"))
    path = joinpath(HERE, name)
    eval_pipe(code; scene=true, render=path, view=view, size=1024)
    println("rendered: ", path)
end

for name in ("vertical_sand_mill.glb", "vertical_sand_mill.obj")
    path = joinpath(HERE, name)
    eval_pipe(code; scene=true, out=path)
    println("exported: ", path)
end

# cutaway detail of the water stub (open bore visible)
detail = read(joinpath(HERE, "water_stub_section.sculta"), String)
detail_png = joinpath(HERE, "water_stub_section.png")
eval_pipe(detail; render=detail_png, view="iso", size=900)
println("rendered: ", detail_png)

# spindle + laminations on their own, whole shaft in frame
shaft = read(joinpath(HERE, "shaft_discs.sculta"), String)
shaft_png = joinpath(HERE, "shaft_discs.png")
eval_pipe(shaft; scene=true, render=shaft_png, view="front", size=900)
println("rendered: ", shaft_png)
