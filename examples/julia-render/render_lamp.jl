# Render a Sculta scene through the Julia binding (`using Sculta`).
#
#   SCULTA_BIN=target/release/sculta julia --project=julia examples/julia-render/render_lamp.jl
#
# `eval_pipe(...; scene=true, render=...)` drives the native engine and returns
# the usual CLI observation (parts, invariants, contacts) while writing the PNG.

using Sculta

const HERE = @__DIR__
const SOURCE = joinpath(HERE, "study_lamp.sculta")
const PNG = joinpath(HERE, "study_lamp.png")

code = read(SOURCE, String)
observation = eval_pipe(code; scene=true, render=PNG, view="front", size=1024)
print(observation)
println("rendered: ", PNG)
