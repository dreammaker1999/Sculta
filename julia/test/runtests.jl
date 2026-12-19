using Test
using Sculta

# `SCULTA_BIN` points at a native `sculta` binary (built from `crates/` or a release
# artifact); when unset, `Sculta.find_binary` searches PATH and the package root.
const BIN_PATH = get(ENV, "SCULTA_BIN", nothing)

const PNG_MAGIC = UInt8[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]

@testset "Sculta.jl binding" begin
    @testset "find_binary" begin
        bin = find_binary(bin_path=BIN_PATH)
        @test isfile(bin)
        @test success(run(ignorestatus(`$bin --version`)))
        @test_throws ErrorException find_binary(bin_path="/definitely/not/here/sculta")
    end

    @testset "spec" begin
        text = spec(bin_path=BIN_PATH)
        @test !isempty(text)
        @test occursin("Sculta-Pipe", text)
        @test occursin("box(", text)

        grammar = spec(gbnf=true, bin_path=BIN_PATH)
        @test occursin("::=", grammar)
    end

    @testset "eval_pipe (text)" begin
        report = eval_pipe("flange = box(4, 2, 0.4) | cut(cyl(0.5, 1))"; bin_path=BIN_PATH)
        @test report isa String
        @test occursin("WT=ok", report)
        @test occursin("flange", report)
    end

    @testset "eval_pipe (json + options)" begin
        obs = eval_pipe("a = box(5, 5, 5)"; as_json=true, bin_path=BIN_PATH)
        @test obs isa AbstractDict
        @test obs["ok"] === true
        @test obs["parts"]["a"]["faces"] == 6
        @test obs["parts"]["a"]["watertight"] === true

        @test occursin("unit=mm",
                       eval_pipe("a = box(10, 10, 10)"; unit="mm", bin_path=BIN_PATH))

        scene = eval_pipe("a = box(4, 4, 4)\nb = cyl(1, 2) | move(5, 0, 0)";
                          scene=true, as_json=true, bin_path=BIN_PATH)
        @test length(scene["parts"]) == 2
    end

    @testset "export_mesh" begin
        box = "a = box(10, 10, 10)"

        glb = export_mesh(box; bin_path=BIN_PATH)
        @test length(glb) > 100
        @test glb[1:4] == UInt8['g', 'l', 'T', 'F']

        obj = export_mesh(box, "obj"; bin_path=BIN_PATH)
        obj_text = String(copy(obj))  # `String(::Vector{UInt8})` would take ownership
        @test occursin("v ", obj_text)
        @test occursin("f ", obj_text)

        stl = export_mesh(box, ".stl"; bin_path=BIN_PATH)
        @test occursin("binary STL", String(copy(stl)))
    end

    @testset "render_png" begin
        png = render_png("a = box(10, 10, 10)", 128; bin_path=BIN_PATH)
        @test png[1:8] == PNG_MAGIC

        mktempdir() do dir
            path = joinpath(dir, "preview.png")
            eval_pipe("a = box(10, 10, 10)"; render=path, size=128, view="top",
                      bin_path=BIN_PATH)
            @test read(path)[1:8] == PNG_MAGIC
        end
    end

    @testset "draw_svg" begin
        svg = draw_svg("a = box(10, 10, 10)"; bin_path=BIN_PATH)
        @test occursin("<svg", svg)
    end

    @testset "readable errors" begin
        err = try
            eval_pipe("not valid !!!"; bin_path=BIN_PATH)
            nothing
        catch exc
            exc
        end
        @test err isa ErrorException
        @test occursin("sculta eval failed (exit 1)", err.msg)
        @test occursin("unexpected character", err.msg)

        json_err = try
            eval_pipe("not valid !!!"; as_json=true, bin_path=BIN_PATH)
            nothing
        catch exc
            exc
        end
        @test json_err isa ErrorException
        @test occursin("unexpected character", json_err.msg)
    end

    @testset "cli passthrough" begin
        @test run_cli(["--version"]; bin_path=BIN_PATH) == 0
        @test run_cli(["definitely-not-a-subcommand"]; bin_path=BIN_PATH) != 0
    end
end
