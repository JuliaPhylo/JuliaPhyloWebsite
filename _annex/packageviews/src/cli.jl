function parse_timestamp(value::AbstractString)::DateTime
    occursin(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$", value) ||
        throw(ArgumentError("--date-generated must have format YYYY-MM-DDTHH:mm:ss"))
    return DateTime(value, dateformat"yyyy-mm-ddTHH:MM:SS")
end

function parse_options(arguments::AbstractVector{String})::GenerationOptions
    project_home = dirname(@__DIR__)
    repository = normpath(joinpath(project_home, "..", ".."))
    settings = ArgParseSettings(;
        description = "Generate task-view.qmd from local package inventory and Otera templates.",
        exc_handler = (settings, err) -> throw(err),
    )
    @add_arg_table! settings begin
        "--output"
        help = "Output QMD path"
        default = joinpath(repository, "task-view.qmd")
        "--data-source"
        help = "Directory of package YAML records"
        default = joinpath(repository, "packagedata")
        "--fields-config"
        help = "Ordered field vocabulary"
        default = joinpath(project_home, "config", "taskview.fields.yaml")
        "--body-template"
        help = "Body template"
        default = joinpath(project_home, "templates", "_task-view.qmd")
        "--frontmatter-template"
        help = "Front matter YAML template, without fences"
        default = joinpath(project_home, "templates", "_task-view.frontmatter.yaml")
        "--date-generated"
        help = "Fixed local timestamp YYYY-MM-DDTHH:mm:ss; default: current local time"
        "--check"
        help = "Compare with existing output, ignoring only date-generated; do not write"
        action = :store_true
        "--verbose", "-v"
        help = "Repeat for more logging: -v Warn, -vv Info (default), -vvv Debug"
        action = :count_invocations
        "--quiet"
        help = "Only log errors"
        action = :store_true
    end
    parsed = parse_args(arguments, settings)
    verbosity = parsed["verbose"] == 0 ? 2 : parsed["verbose"]
    parsed["quiet"] && parsed["verbose"] != 0 &&
        throw(ArgumentError("--quiet cannot be combined with -v"))
    log_level = parsed["quiet"] ? Error : verbosity == 1 ? Warn : verbosity == 2 ? Info : Debug
    timestamp = parsed["date-generated"] === nothing ? now() : parse_timestamp(parsed["date-generated"])
    return GenerationOptions(
        abspath(parsed["output"]), abspath(parsed["data-source"]), abspath(parsed["fields-config"]),
        abspath(parsed["body-template"]), abspath(parsed["frontmatter-template"]),
        timestamp, parsed["check"], log_level,
    )
end

function validate_output_path(options::GenerationOptions)::Nothing
    output = ispath(options.output) ? realpath(options.output) : abspath(options.output)
    inputs = [options.fields_config, options.body_template, options.frontmatter_template]
    append!(inputs, inventory_paths(options.data_source))
    any(path -> realpath(path) == output, inputs) &&
        throw(ArgumentError("Output path would overwrite a generator input: $(options.output)"))
    isdir(options.output) && throw(ArgumentError("Output path is a directory: $(options.output)"))
    isdir(dirname(options.output)) ||
        throw(ArgumentError("Output directory does not exist: $(dirname(options.output))"))
    return nothing
end

"Replace a completed output in one rename, keeping the old output on render/write failure."
function write_atomic(path::AbstractString, document::AbstractString)::Nothing
    temporary, io = mktemp(dirname(path))
    try
        write(io, document)
        close(io)
        chmod(temporary, isfile(path) ? filemode(path) & 0o777 : 0o644)
        Base.Filesystem.rename(temporary, path)
    finally
        isopen(io) && close(io)
        isfile(temporary) && rm(temporary)
    end
    return nothing
end

function run_generation(options::GenerationOptions)::Int
    fields = load_fields(options.fields_config)
    records = load_inventory(options.data_source, fields)
    validate_output_path(options)
    @info "Loaded package inventory" packages = length(records)
    @debug "Generation inputs" options.data_source options.fields_config options.body_template options.frontmatter_template
    document = generate_document(records, fields, options.body_template, options.frontmatter_template, options.date_generated)
    if options.check
        matches = isfile(options.output) &&
            without_generation_date(read(options.output, String)) == without_generation_date(document)
        if matches
            @info "Task view is current" output = options.output
            return 0
        end
        @error "Task view differs from its inputs; regenerate it" output = options.output
        return 1
    end
    write_atomic(options.output, document)
    @info "Generated task view" output = options.output
    return 0
end

function main(arguments::AbstractVector{String} = ARGS)::Int
    try
        options = parse_options(arguments)
        return with_logger(ConsoleLogger(stderr, options.log_level)) do
            run_generation(options)
        end
    catch err
        err isa InterruptException && rethrow()
        @error sprint(showerror, err)
        return 1
    end
end
