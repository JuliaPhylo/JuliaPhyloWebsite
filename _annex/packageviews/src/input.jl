"Load exactly one YAML mapping and reject duplicate mapping keys."
function parse_yaml_mapping(text::AbstractString, source::AbstractString)::AbstractDict
    # YAML's public constructor extension lets us reject duplicates before data is lost.
    constructors = Dict{String, Function}(
        "tag:yaml.org,2002:timestamp" => YAML.construct_scalar,
        "tag:yaml.org,2002:map" => (constructor, node) -> YAML.construct_mapping(
            OrderedDict{String, Any}, constructor, node; strict_unique_keys = true
        ),
    )
    documents = collect(YAML.load_all(IOBuffer(text), YAML.SafeConstructor(constructors)))
    length(documents) == 1 || throw(ArgumentError("$source: expected one YAML document"))
    mapping = only(documents)
    mapping isa AbstractDict || throw(ArgumentError("$source: expected a YAML mapping"))
    return mapping
end

function read_yaml_mapping(path::AbstractString)::AbstractDict
    try
        return parse_yaml_mapping(read(path, String), path)
    catch err
        throw(ArgumentError("$path: $(sprint(showerror, err))"))
    end
end

function required_string(mapping::AbstractDict, key::AbstractString, source::AbstractString)::String
    value = get(mapping, key, nothing)
    value isa AbstractString && !isempty(strip(value)) ||
        throw(ArgumentError("$source: '$key' must be a nonempty string"))
    return String(value)
end

function optional_string(mapping::AbstractDict, key::AbstractString, source::AbstractString)::Union{Nothing, String}
    value = get(mapping, key, nothing)
    value === nothing && return nothing
    value isa AbstractString || throw(ArgumentError("$source: '$key' must be a string or null"))
    return isempty(strip(value)) ? nothing : String(value)
end

function validate_key(key::AbstractString, source::AbstractString)::String
    occursin(r"^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$", key) ||
        throw(ArgumentError("$source: '$key' must be lowercase kebab-case"))
    return String(key)
end

function parse_field(value::AbstractDict, source::AbstractString)::FieldSpec
    allowed = Set(["field", "description", "task-view-heading", "aliases", "children"])
    unknown = setdiff(Set(keys(value)), allowed)
    isempty(unknown) || throw(ArgumentError("$source: unknown vocabulary keys $(sort!(collect(unknown)))"))
    field = validate_key(required_string(value, "field", source), source)
    description = required_string(value, "description", source)
    heading = optional_string(value, "task-view-heading", source)
    aliases = get(value, "aliases", [])
    aliases isa AbstractVector && all(x -> x isa AbstractString, aliases) ||
        throw(ArgumentError("$source/$field: aliases must be a sequence of strings"))
    children = get(value, "children", [])
    children isa AbstractVector && all(x -> x isa AbstractDict, children) ||
        throw(ArgumentError("$source/$field: children must be a sequence of mappings"))
    # Allow graphtype field to have children for graph type keywords
    is_graphtype = field == "graphtype"
    heading === nothing && (!isempty(children) || !isempty(aliases)) && !is_graphtype &&
        throw(ArgumentError("$source/$field: only task sections may have children or aliases"))
    return FieldSpec(
        field, description, heading,
        [validate_key(alias, source) for alias in aliases],
        FieldSpec[parse_field(child, "$source/$field") for child in children],
    )
end

function all_fields(fields::AbstractVector{FieldSpec})::Vector{FieldSpec}
    return reduce(vcat, ([field; all_fields(field.children)] for field in fields); init = FieldSpec[])
end

function load_fields(path::AbstractString)::Vector{FieldSpec}
    config = read_yaml_mapping(path)
    Set(keys(config)) == Set(["fields"]) || throw(ArgumentError("$path: expected only a 'fields' key"))
    values = config["fields"]
    values isa AbstractVector && all(x -> x isa AbstractDict, values) ||
        throw(ArgumentError("$path: fields must be an ordered YAML sequence"))
    fields = FieldSpec[parse_field(value, path) for value in values]
    nodes = all_fields(fields)
    names = [field.field for field in nodes]
    length(unique(names)) == length(names) || throw(ArgumentError("$path: duplicate field name"))
    anchors = String[]
    for field in nodes
        field.heading === nothing && continue
        append!(anchors, [field.field; field.aliases])
        all(child -> child.heading !== nothing, field.children) ||
            throw(ArgumentError("$path: task children must have headings"))
    end
    length(unique(anchors)) == length(anchors) ||
        throw(ArgumentError("$path: duplicate canonical anchor or alias"))
    return fields
end

function parse_tasks(values::AbstractVector, fields::AbstractVector{FieldSpec}, source::AbstractString)::Vector{TaskAssignment}
    allowed = Dict(field.field => field for field in fields if field.heading !== nothing)
    tasks = TaskAssignment[]
    seen = Set{String}()
    for value in values
        value isa AbstractDict && length(value) == 1 ||
            throw(ArgumentError("$source: each task must be a single-key mapping"))
        key, content = only(value)
        haskey(allowed, key) || throw(ArgumentError("$source: unknown task '$key'"))
        key in seen && throw(ArgumentError("$source: repeated task '$key'"))
        push!(seen, key)
        field = allowed[key]
        if isempty(field.children)
            content === nothing || content isa AbstractString ||
                throw(ArgumentError("$source/$key: expected description text or null"))
            description = content === nothing || isempty(strip(content)) ? nothing : String(content)
            push!(tasks, TaskAssignment(key, description))
        else
            content isa AbstractVector || throw(ArgumentError("$source/$key: expected a subtask sequence"))
            append!(tasks, parse_tasks(content, field.children, "$source/$key"))
        end
    end
    return tasks
end

function validate_date(value::AbstractString, source::AbstractString)::String
    value == "0000-00-00" && return String(value)
    occursin(r"^\d{4}-\d{2}-\d{2}$", value) ||
        throw(ArgumentError("$source: expected YYYY-MM-DD or 0000-00-00"))
    try
        Date(value, dateformat"yyyy-mm-dd")
    catch
        throw(ArgumentError("$source: invalid date '$value'"))
    end
    return String(value)
end

function validate_url(value::AbstractString, source::AbstractString)::String
    occursin(r"^(https?|s?ftp)://[^\s/]+(?:/[^\s]*)?$", value) ||
        throw(ArgumentError("$source: expected an http, https, ftp, or sftp URL"))
    return String(value)
end

function parse_package(path::AbstractString, fields::AbstractVector{FieldSpec})::PackageRecord
    mapping = read_yaml_mapping(path)
    known = Set(field.field for field in fields if field.heading === nothing)
    unknown = setdiff(Set(keys(mapping)), known)
    isempty(unknown) ||
        throw(ArgumentError("$path: fields missing from vocabulary: $(join(sort!(collect(unknown)), ", "))"))
    id = splitext(basename(path))[1]
    occursin(r"^[A-Za-z0-9_][A-Za-z0-9_.-]*$", id) ||
        throw(ArgumentError("$path: filename is not a valid package identifier"))
    title = required_string(mapping, "title", path)
    kind = required_string(mapping, "type", path)
    kind in ("package", "jll") || throw(ArgumentError("$path: type must be package or jll"))
    description = optional_string(mapping, "message", path)
    url = validate_url(required_string(mapping, "url", path), "$path/url")
    version = get(mapping, "version", nothing)
    version === nothing || (version isa AbstractString && !isempty(strip(version))) ||
        (version isa Real && !(version isa Bool) && isfinite(version)) ||
        throw(ArgumentError("$path: version must be a string, finite number, or null"))
    released = optional_string(mapping, "date-released", path)
    released === nothing || validate_date(released, "$path/date-released")
    updated = optional_string(mapping, "date-updated", path)
    updated === nothing || validate_date(updated, "$path/date-updated")
    curated = validate_date(required_string(mapping, "date-curated", path), "$path/date-curated")
    registered = get(mapping, "registered", nothing)
    registered isa Bool || throw(ArgumentError("$path: registered must be boolean"))
    uuid = required_string(mapping, "uuid", path)
    if uuid == "notregistered"
        registered && throw(ArgumentError("$path: registered package needs a UUID"))
    else
        try
            uuid = string(UUID(uuid))
        catch
            throw(ArgumentError("$path: invalid UUID '$uuid'"))
        end
    end
    task_values = get(mapping, "task", [])
    task_values === nothing && (task_values = [])
    task_values isa AbstractVector || throw(ArgumentError("$path: task must be a sequence or null"))
    tasks = parse_tasks(task_values, fields, path)
    source_url = optional_string(mapping, "source-url", path)
    source_url === nothing || validate_url(source_url, "$path/source-url")
    return PackageRecord(
        id, title, kind, description, url, version === nothing ? nothing : string(version), released, updated, curated,
        registered, uuid, tasks, source_url, mapping,
    )
end

function inventory_paths(directory::AbstractString)::Vector{String}
    isdir(directory) || throw(ArgumentError("Data source is not a directory: $directory"))
    paths = sort!(
        filter(
            path -> isfile(path) && lowercase(splitext(path)[2]) in (".yaml", ".yml"),
            readdir(directory; join = true)
        )
    )
    isempty(paths) && throw(ArgumentError("No YAML package records in $directory"))
    return paths
end

function load_inventory(directory::AbstractString, fields::AbstractVector{FieldSpec})::Vector{<:PackageRecord}
    paths = inventory_paths(directory)
    records = [parse_package(path, fields) for path in paths]
    for (label, values) in (
            ("identifier", [lowercase(record.id) for record in records]),
            ("title", [lowercase(record.title) for record in records]),
            ("UUID", [record.uuid for record in records if record.uuid != "notregistered"]),
        )
        length(unique(values)) == length(values) ||
            throw(ArgumentError("$directory: duplicate package $label"))
    end
    sort!(records; by = record -> (lowercase(record.title), record.title, record.id))
    return records
end
