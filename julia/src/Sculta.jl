"""Julia client for the Sculta headless 3D polyhedral modeling engine.

This is the Julia replacement for the upstream zero-dependency Python helper
(`sandbox/sculta.py`, removed in this repository). It keeps the exact same
behaviour and surface: a thin, dependency-free (except `JSON` for
`as_json=true`) wrapper that locates a native `sculta` binary and drives it
through its CLI.

```julia
using Sculta

obs = eval_pipe("flange = box(4, 2, 0.4) | cut(cyl(0.5, 1))",
                out = "flange.glb", render = "flange.png")
println(obs)
```

The engine itself (Rust crates under `crates/`) is unmodified upstream code;
only this binding layer differs. `run_cli(args)` forwards arguments straight to
the native CLI (the equivalent of `python sculta.py ...`); on Julia ≥ 1.12 the
same is available as `julia -m Sculta <cli args>`.
"""
module Sculta

using JSON

export find_binary, spec, eval_pipe, export_mesh, render_png, draw_svg, run_cli

const _CACHED_BIN = Ref{Union{Nothing,String}}(nothing)

"""Return `true` when `path` is a file that runs `sculta --version` successfully (10 s timeout)."""
function _is_runnable(path::AbstractString)
    isfile(path) || return false
    try
        proc = run(pipeline(Cmd(String[path, "--version"]); stdout=devnull, stderr=devnull);
                   wait=false)
        deadline = time() + 10
        while !Base.process_exited(proc) && time() < deadline
            sleep(0.05)
        end
        if !Base.process_exited(proc)
            kill(proc)
            wait(proc)
            return false
        end
        return success(proc)
    catch
        return false
    end
end

"""Make `candidate` executable (falling back to a `/tmp` copy on `noexec` mounts) and return its path."""
function _ensure_executable(candidate::AbstractString)
    isfile(candidate) || return nothing
    try
        chmod(candidate, filemode(candidate) | 0o111)
    catch
    end
    _is_runnable(candidate) && return abspath(candidate)

    # Fallback for noexec mounts (e.g. /mnt/data in ChatGPT VM or read-only layers):
    # copy to a writable temp directory and mark executable.
    tmp_bin = joinpath(tempdir(), "sculta")
    try
        if abspath(tmp_bin) != abspath(candidate)
            cp(candidate, tmp_bin; force=true)
        end
        chmod(tmp_bin, 0o755)
        _is_runnable(tmp_bin) && return tmp_bin
    catch
    end
    return nothing
end

"""
    find_binary(; bin_path = nothing) -> String

Locate a runnable `sculta` binary, copying it out of `noexec` mounts if needed.

Search order: `bin_path`, `\$SCULTA_BIN`, the package root, `$(tempdir())/sculta`,
`/opt/bin/sculta` (AWS Lambda layer), `/mnt/data/sculta` (ChatGPT VM), and `PATH`.
Throws a readable error when nothing is runnable.
"""
function find_binary(; bin_path=nothing)
    if bin_path !== nothing
        resolved = _ensure_executable(String(bin_path))
        resolved === nothing &&
            error("Sculta binary at '$(bin_path)' could not be executed.")
        return resolved
    end

    cached = _CACHED_BIN[]
    if cached !== nothing && isfile(cached)
        return cached
    end

    candidates = String[]
    env_bin = get(ENV, "SCULTA_BIN", "")
    isempty(env_bin) || push!(candidates, env_bin)
    append!(candidates, [
        joinpath(pkgdir(@__MODULE__), "sculta"),
        joinpath(tempdir(), "sculta"),
        "/opt/bin/sculta",
        "/mnt/data/sculta",
    ])
    on_path = Sys.which("sculta")
    on_path === nothing || push!(candidates, on_path)

    for cand in candidates
        resolved = _ensure_executable(cand)
        if resolved !== nothing
            _CACHED_BIN[] = resolved
            return resolved
        end
    end

    error("Could not find a runnable `sculta` binary. Place `sculta` in the package " *
          "root or on PATH, set SCULTA_BIN, or pass bin_path=...")
end

"""Run `args`, returning `(exitcode, stdout, stderr)` without throwing on failure."""
function _capture(args::Vector{String}; input::Union{Nothing,String}=nothing)
    out = IOBuffer()
    err = IOBuffer()
    cmd = Cmd(args)
    proc = if input === nothing
        run(pipeline(ignorestatus(cmd); stdout=out, stderr=err); wait=true)
    else
        run(pipeline(ignorestatus(cmd); stdin=IOBuffer(input), stdout=out, stderr=err); wait=true)
    end
    return proc.exitcode, String(take!(out)), String(take!(err))
end

"""Return the compact Sculta-Pipe spec, or the formal GBNF grammar when `gbnf=true`."""
function spec(; dialect::AbstractString="pipe", gbnf::Bool=false, bin_path=nothing)
    args = String[find_binary(bin_path=bin_path), "spec", "--dialect", dialect]
    gbnf && push!(args, "--gbnf")
    code, out, err = _capture(args)
    code == 0 || error(strip(isempty(strip(err)) ? out : err))
    return out
end

"""
    eval_pipe(code; strict=true, dialect="pipe", unit=nothing, scene=false,
              out=nothing, render=nothing, view=nothing, draw=nothing, size=512,
              as_json=false, bin_path=nothing)

Evaluate a Sculta-Pipe script and optionally export a mesh (`out`), a PNG preview
(`render`, `size`, `view`) and an SVG blueprint (`draw`).

Returns the CLI report as a `String`, or the parsed JSON as a `JSON.Object`
(`AbstractDict{String,Any}`) when `as_json=true`. Non-zero exits raise an
`ErrorException` carrying the CLI's own diagnostic instead of returning garbage.
"""
function eval_pipe(code::AbstractString;
                   strict::Bool=true,
                   dialect::AbstractString="pipe",
                   unit::Union{Nothing,AbstractString}=nothing,
                   scene::Bool=false,
                   out=nothing,
                   render=nothing,
                   view::Union{Nothing,AbstractString}=nothing,
                   draw=nothing,
                   size::Integer=512,
                   as_json::Bool=false,
                   bin_path=nothing)
    args = String[find_binary(bin_path=bin_path), "eval", "--dialect", dialect,
                  strict ? "--strict" : "--no-strict"]
    unit === nothing || append!(args, ["--unit", String(unit)])
    scene && push!(args, "--scene")
    as_json && push!(args, "--json")
    out === nothing || append!(args, ["--out", String(out)])
    if render !== nothing
        append!(args, ["--render", String(render), "--size", string(size)])
        view === nothing || append!(args, ["--view", String(view)])
    end
    draw === nothing || append!(args, ["--draw", String(draw)])

    code_, stdout, stderr = _capture(args; input=String(code))
    if code_ != 0
        detail = strip(isempty(strip(stderr)) ? stdout : stderr)
        error("sculta eval failed (exit $(code_)): $(detail)")
    end
    return as_json ? JSON.parse(stdout) : stdout
end

"""
    export_mesh(code, fmt = "glb"; strict=true, dialect="pipe", bin_path=nothing) -> Vector{UInt8}

Evaluate a Sculta-Pipe script and return the exported mesh bytes
(`glb`, `step`, `3mf`, `stl`, `obj`).
"""
function export_mesh(code::AbstractString, fmt::AbstractString="glb";
                     strict::Bool=true, dialect::AbstractString="pipe", bin_path=nothing)
    ext = lowercase(String(lstrip(fmt, '.')))
    return mktempdir(; prefix="sculta_") do dir
        out_path = joinpath(dir, "part.$(ext)")
        eval_pipe(code; strict=strict, dialect=dialect, out=out_path, bin_path=bin_path)
        read(out_path)
    end
end

"""Evaluate a Sculta-Pipe script and return the studio preview PNG bytes."""
function render_png(code::AbstractString, size::Integer=512;
                    strict::Bool=true, dialect::AbstractString="pipe", bin_path=nothing)
    return mktempdir(; prefix="sculta_") do dir
        png_path = joinpath(dir, "preview.png")
        eval_pipe(code; strict=strict, dialect=dialect, render=png_path, size=size,
                  bin_path=bin_path)
        read(png_path)
    end
end

"""Evaluate a Sculta-Pipe script and return the dimensioned SVG blueprint text."""
function draw_svg(code::AbstractString;
                  strict::Bool=true, dialect::AbstractString="pipe", bin_path=nothing)
    return mktempdir(; prefix="sculta_") do dir
        svg_path = joinpath(dir, "blueprint.svg")
        eval_pipe(code; strict=strict, dialect=dialect, draw=svg_path, bin_path=bin_path)
        read(svg_path, String)
    end
end

"""Forward `args` to the native `sculta` CLI on the inherited stdio and return its exit code."""
function run_cli(args; bin_path=nothing)
    cmd = Cmd(vcat(find_binary(bin_path=bin_path), String.(collect(args))))
    return run(ignorestatus(cmd)).exitcode
end

@static if VERSION >= v"1.11"
    # `julia -m Sculta <args>` (Julia ≥ 1.12) — the analogue of `python sculta.py <args>`.
    function (@main)(args)
        exit(run_cli(args))
    end
end

end # module Sculta
