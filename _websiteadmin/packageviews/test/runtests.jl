using Test: @test, @testset, @test_throws
using Dates: DateTime
using Logging: Debug, Error, Info, Warn, NullLogger, with_logger

const PROJECT_HOME = dirname(@__DIR__)
const REPOSITORY = normpath(joinpath(PROJECT_HOME, "..", ".."))
const FIELDS_PATH = joinpath(REPOSITORY, "_websiteadmin", "config", "taskview.fields.yaml")
const BODY_PATH = joinpath(PROJECT_HOME, "templates", "_task-view.qmd")
const FRONTMATTER_PATH = joinpath(PROJECT_HOME, "templates", "_task-view.frontmatter.yaml")
const SCRIPT_PATH = joinpath(PROJECT_HOME, "src", "generate_taskview.jl")
const FIXED_TIME = DateTime(2026, 12, 9, 12, 34, 56)

pushfirst!(LOAD_PATH, PROJECT_HOME)
include(joinpath(PROJECT_HOME, "src", "PackageViews.jl"))
using .PackageViews: PackageViews
using DataStructures: OrderedDict
import YAML

include("fixtures.jl")
include("input.jl")
include("render.jl")
include("cli.jl")
