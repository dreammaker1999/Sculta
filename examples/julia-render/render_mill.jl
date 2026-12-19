# Render the vertical sand mill scene through the Julia binding.
#
#   SCULTA_BIN=target/release/sculta julia --project=julia examples/julia-render/render_mill.jl
#
# Multi-part scenes need `eval_pipe(...; scene=true, render=...)`; `render_png`
# has no `scene` keyword and only renders single-part scripts.

using Sculta

const HERE = @__DIR__
const SOURCE = joinpath(HERE, "vertical_sand_mill.sculta")
const PNG = joinpath(HERE, "vertical_sand_mill.png")

code = read(SOURCE, String)
observation = eval_pipe(code; scene=true, render=PNG, view="front", size=1024)
print(observation)
println("rendered: ", PNG)
