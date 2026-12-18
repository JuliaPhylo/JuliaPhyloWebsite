#!/usr/bin/env julia

include("PackageViews.jl")

if abspath(PROGRAM_FILE) == @__FILE__
    exit(PackageViews.main())
end
