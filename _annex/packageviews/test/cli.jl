function run_cli(arguments::AbstractVector{String}, directory::AbstractString)::Tuple{Int, String, String}
    command = Cmd([Base.julia_cmd().exec; "--startup-file=no"; "--project=$PROJECT_HOME"; SCRIPT_PATH; arguments])
    output, errors = IOBuffer(), IOBuffer()
    process = run(pipeline(ignorestatus(Cmd(command; dir = directory)); stdout = output, stderr = errors))
    return process.exitcode, String(take!(output)), String(take!(errors))
end

@testset "Command options and safe writes" begin
    @test PackageViews.parse_options(String[]).log_level == Info
    @test PackageViews.parse_options(["-v"]).log_level == Warn
    @test PackageViews.parse_options(["-vv"]).log_level == Info
    @test PackageViews.parse_options(["-vvvv"]).log_level == Debug
    @test PackageViews.parse_options(["--quiet"]).log_level == Error
    @test_throws ArgumentError PackageViews.parse_options(["--quiet", "-v"])
    @test_throws ArgumentError PackageViews.parse_options(["--date-generated", "2026-1-1"])
    @test PackageViews.parse_options(String[]).output == joinpath(REPOSITORY, "task-view.qmd")
    with_inventory() do directory
        output = joinpath(directory, "result.qmd")
        arguments = ["--data-source", directory, "--output", output, "--date-generated", "2026-12-09T12:34:56", "--quiet"]
        @test PackageViews.main(arguments) == 0
        original = read(output, String)
        @test PackageViews.main([arguments; "--check"]) == 0
        @test read(output, String) == original
        bad = joinpath(directory, "broken.qmd")
        write(bad, "{{{ missing_variable }}}")
        with_logger(NullLogger()) do
            @test PackageViews.main([arguments; "--body-template"; bad]) == 1
            @test read(output, String) == original
            @test PackageViews.main([arguments; "--output"; joinpath(directory, "Alpha.yaml")]) == 1
            @test PackageViews.main([arguments; "--output"; bad; "--body-template"; bad]) == 1
        end
        write(output, original * "Changed.\n")
        redirect_stderr(devnull) do
            @test PackageViews.main([arguments; "--check"]) == 1
        end
        @test read(output, String) == original * "Changed.\n"
        # Test the actual entry point from another working directory.
        code, stdout, stderr = run_cli(
            [
                "--output", "cli.qmd", "--data-source", directory, "--fields-config", FIELDS_PATH,
                "--body-template", BODY_PATH, "--frontmatter-template", FRONTMATTER_PATH,
                "--date-generated", "2026-12-09T12:34:56", "-vvv",
            ], directory,
        )
        @test code == 0
        @test isempty(stdout)
        @test occursin("Debug", stderr)
        @test read(joinpath(directory, "cli.qmd"), String) == original
        code, _, _ = run_cli(["--output", "cli.qmd", "--data-source", directory, "--check", "--quiet"], directory)
        @test code == 0
        code, stdout, _ = run_cli(["--help"], directory)
        @test code == 0
        @test occursin("--frontmatter-template", stdout)
    end
end
