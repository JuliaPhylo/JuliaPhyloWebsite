#!/usr/bin/env julia

#= script used by the github workflow in
`.github/workflows/new-software-createPR.yml`
after a github issue is submitted from the issue template in
`.github/ISSUE_TEMPLATE/new-software.yml`
to create a pull request that adds a new yaml file
`packagedata/NewPackage.yaml` for a package named `NewPackage.jl`.

fixit: OUTPUT_DIR is defined as ".". Shouldn't this be "packagedata" instead?
=#

using YAML
using CSV
using DataFrames

function escape_yaml_str(s::AbstractString)
    s_clean = replace(String(s), "\\" => "\\\\", "\"" => "\\\"", "\r\n" => " ", "\n" => " ")
    return "\"$(strip(s_clean))\""
end

function clean_field(val::AbstractString)
    v = strip(val)
    if isempty(v) || v == "_No response_" || lowercase(v) == "none"
        return ""
    end
    return String(v)
end

function parse_authors(raw::AbstractString)
    parts = String[]
    for line in split(raw, r"\r?\n")
        for piece in split(line, ",")
            p = strip(piece)
            !isempty(p) && push!(parts, p)
        end
    end
    return parts
end

function sanitize_slug(title::AbstractString)
    s = lowercase(strip(title))
    s = replace(s, r"\.jl$" => "")
    s = replace(s, r"[^a-z0-9\-]+" => "-")
    s = replace(s, r"^-+|-+$" => "")
    return isempty(s) ? "software-entry" : s
end

function output_filename(title::AbstractString)
    stem = replace(strip(title), r"\.jl$"i => "")
    stem = replace(stem, r"[^A-Za-z0-9._-]+" => "_")
    return "$(stem).yaml"
end

function write_github_env(key::AbstractString, value::AbstractString)
    env_path = get(ENV, "GITHUB_ENV", "")
    isempty(env_path) && return
    open(env_path, "a") do io
        println(io, "$(key)=$(value)")
    end
end

struct VocabField
    field::String
    description::String
    task_view_heading::Union{String, Nothing}
    children::Vector{VocabField}
    aliases::Vector{String}
end

function parse_vocab_field(d::Dict)
    return VocabField(
        get(d, "field", ""),
        get(d, "description", ""),
        get(d, "task-view-heading", nothing),
        [parse_vocab_field(c) for c in get(d, "children", [])],
        get(d, "aliases", String[])
    )
end

function load_vocabulary(path::String)
    data = YAML.load_file(path)
    fields = [parse_vocab_field(f) for f in data["fields"]]
    return fields
end

function load_graphtype_keywords(path::String)
    df = CSV.read(path, DataFrame)
    keywords = df.keyword |> collect
    return keywords
end

function collect_leaf_tasks(fields::Vector{VocabField})
    leaves = Dict{String, VocabField}()
    for f in fields
        if f.task_view_heading !== nothing && isempty(f.children)
            leaves[f.field] = f
        end
        merge!(leaves, collect_leaf_tasks(f.children))
    end
    return leaves
end

function collect_parent_tasks(fields::Vector{VocabField})
    parents = Dict{String, Tuple{String, Vector{VocabField}}}()  # parent_field -> (heading, children)
    for f in fields
        if f.task_view_heading !== nothing && !isempty(f.children)
            parents[f.field] = (f.task_view_heading, f.children)
        end
        merge!(parents, collect_parent_tasks(f.children))
    end
    return parents
end

function build_task_hierarchy(fields::Vector{VocabField})
    """Returns (leaf_tasks, parent_to_children, field_to_heading)"""
    leaf_tasks = collect_leaf_tasks(fields)
    parent_to_children = Dict{String, Vector{String}}()
    field_to_heading = Dict{String, String}()

    for f in fields
        if f.task_view_heading !== nothing
            field_to_heading[f.field] = f.task_view_heading
        end
        if f.task_view_heading !== nothing && !isempty(f.children)
            parent_to_children[f.field] = [c.field for c in f.children]
        end
        # Recurse
        child_leaves, child_parents, child_headings = build_task_hierarchy(f.children)
        merge!(leaf_tasks, child_leaves)
        merge!(parent_to_children, child_parents)
        merge!(field_to_heading, child_headings)
    end
    return leaf_tasks, parent_to_children, field_to_heading
end

function main()
    vocab_path = get(ENV, "VOCAB_PATH", "_websiteadmin/config/taskview.fields.yaml")
    graphtype_csv_path = get(ENV, "GRAPHTYPE_CSV_PATH", "_websiteadmin/config/graphtype_keywords.csv")
    fields = load_vocabulary(vocab_path)
    graphtype_keywords = load_graphtype_keywords(graphtype_csv_path)
    leaf_tasks, parent_to_children, field_to_heading = build_task_hierarchy(fields)

    # Read required fields from environment
    title = clean_field(get(ENV, "INPUT_SOFTWARE-TITLE", ""))
    message = clean_field(get(ENV, "INPUT_ONE-LINE-MESSAGE", ""))
    sw_type = clean_field(get(ENV, "INPUT_SOFTWARE-TYPE", ""))
    url = clean_field(get(ENV, "INPUT_URL", ""))
    version = clean_field(get(ENV, "INPUT_VERSION", ""))
    date_released = clean_field(get(ENV, "INPUT_RELEASE-DATE", ""))
    registered_str = lowercase(clean_field(get(ENV, "INPUT_REGISTERED", "")))
    uuid_raw = clean_field(get(ENV, "INPUT_UUID", ""))

    for (req_label, req_val) in [
        ("Software Title", title),
        ("One-line Message", message),
        ("Software Type", sw_type),
        ("URL where the software is located", url),
        ("Version", version),
        ("Release Date", date_released),
    ]
        if isempty(req_val)
            @error "Missing required field: $(req_label)"
            exit(1)
        end
    end

    is_registered = registered_str == "true"
    uuid_val = is_registered ? uuid_raw : "notregistered"

    # Read optional metadata fields
    abstract_text = clean_field(get(ENV, "INPUT_ABSTRACT", ""))
    source_url = clean_field(get(ENV, "INPUT_SOURCE-URL", ""))
    date_updated = clean_field(get(ENV, "INPUT_DATE-UPDATED", ""))
    authors = parse_authors(clean_field(get(ENV, "INPUT_AUTHORS", "")))

    # Read graph types from checkboxes (comma-separated or space-separated)
    graph_types_raw = clean_field(get(ENV, "INPUT_GRAPH-TYPES", ""))
    graph_types = String[]
    if !isempty(graph_types_raw)
        for gt in split(graph_types_raw, r"[,\s]+")
            gt = strip(gt)
            !isempty(gt) && push!(graph_types, gt)
        end
    end

    # Read additional graph types from open-ended field (comma-separated)
    graph_types_open_raw = clean_field(get(ENV, "INPUT_GRAPH-TYPES-OPEN", ""))
    graph_types_open = String[]
    if !isempty(graph_types_open_raw)
        for gt in split(graph_types_open_raw, ",")
            gt = strip(gt)
            !isempty(gt) && push!(graph_types_open, gt)
        end
    end

    # Validate checkbox graph types against known keywords
    valid_graph_types = Set(graphtype_keywords)
    graph_types = filter(gt -> gt in valid_graph_types, graph_types)

    # Combine checkbox and open-ended graph types (deduplicate)
    all_graph_types = unique(vcat(graph_types, graph_types_open))

    # Read additional tasks (open-ended field)
    additional_tasks = clean_field(get(ENV, "INPUT_ADDITIONAL-TASKS", ""))

    # Build task block dynamically from vocabulary
    task_blocks = String[]
    for (parent_field, children) in parent_to_children
        child_lines = String[]
        for child_field in children
            input_key = "INPUT_$(uppercase(child_field))"
            sub_desc = clean_field(get(ENV, input_key, ""))
            if !isempty(sub_desc)
                push!(child_lines, "    - $(child_field): $(escape_yaml_str(sub_desc))")
            end
        end
        if !isempty(child_lines)
            push!(task_blocks, "  - $(parent_field):\n" * join(child_lines, "\n"))
        end
    end

    # Also handle standalone leaf tasks (those with heading but no parent)
    # These are leaf tasks not in any parent_to_children
    all_child_fields = Set{String}()
    for children in values(parent_to_children)
        union!(all_child_fields, children)
    end
    for (leaf_field, leaf_info) in leaf_tasks
        if leaf_field ∉ all_child_fields
            input_key = "INPUT_$(uppercase(leaf_field))"
            sub_desc = clean_field(get(ENV, input_key, ""))
            if !isempty(sub_desc)
                push!(task_blocks, "  - $(leaf_field): $(escape_yaml_str(sub_desc))")
            end
        end
    end

    out_lines = String[
        "title: $(escape_yaml_str(title))",
        "type: $(escape_yaml_str(sw_type))",
        "message: $(escape_yaml_str(message))",
        "url: $(escape_yaml_str(url))",
        "version: $(escape_yaml_str(version))",
        "date-released: $(escape_yaml_str(date_released))",
        "registered: $(is_registered ? "true" : "false")",
        "uuid: $(escape_yaml_str(uuid_val))",
    ]

    if !isempty(task_blocks)
        push!(out_lines, "task:")
        append!(out_lines, task_blocks)
    else
        push!(out_lines, "task: []")
    end

    push!(out_lines, "date-curated: \"0000-00-00\"")

    if !isempty(date_updated)
        push!(out_lines, "date-updated: $(escape_yaml_str(date_updated))")
    end
    if !isempty(source_url)
        push!(out_lines, "source-url: $(escape_yaml_str(source_url))")
    end
    if !isempty(abstract_text)
        push!(out_lines, "abstract: $(escape_yaml_str(abstract_text))")
    end
    if !isempty(all_graph_types)
        push!(out_lines, "graphtype:")
        for gt in all_graph_types
            push!(out_lines, "  - $(escape_yaml_str(gt))")
        end
    end
    if !isempty(authors)
        push!(out_lines, "authors:")
        for author in authors
            push!(out_lines, "  - name: $(escape_yaml_str(author))")
        end
    end

    if !isempty(additional_tasks)
        push!(out_lines, "additional-tasks: $(escape_yaml_str(additional_tasks))")
    end

    out_dir = get(ENV, "OUTPUT_DIR", ".")
    mkpath(out_dir)
    fname = output_filename(title)
    full_path = joinpath(out_dir, fname)

    write(full_path, join(out_lines, "\n") * "\n")

    slug = sanitize_slug(title)
    normalized_rel_path = replace(normpath(full_path), "\\" => "/")
    write_github_env("SOFTWARE_TITLE", title)
    write_github_env("SOFTWARE_SLUG", slug)
    write_github_env("TARGET_FILE", normalized_rel_path)
    write_github_env("ADDITIONAL_TASKS", additional_tasks)

    println("Generated $(normalized_rel_path)")
end

main()