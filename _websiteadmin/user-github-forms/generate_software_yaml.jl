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
using Random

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
        if occursin("\n", value) || occursin("\r", value)
            delim = "GITHUB_ENV_DELIM_$(randstring(12))"
            println(io, "$(key)<<$(delim)")
            println(io, value)
            println(io, delim)
        else
            println(io, "$(key)=$(value)")
        end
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

# ---------------------------------------------------------------------------
# Issue body parsing
# ---------------------------------------------------------------------------

function load_label_to_fieldid(template_path::String)
    """Load label -> field_id mapping from issue template YAML."""
    label_to_fieldid = Dict{String, String}()
    if !isfile(template_path)
        @warn "Issue template not found at $template_path"
        return label_to_fieldid
    end
    template = YAML.load_file(template_path)
    body = get(template, "body", [])
    for elem in body
        if !haskey(elem, "type")
            continue
        end
        # Get id and label from attributes
        field_id = get(elem, "id", nothing)
        attrs = get(elem, "attributes", Dict())
        label = get(attrs, "label", nothing)
        if field_id !== nothing && label !== nothing
            label_to_fieldid[label] = field_id
        end
    end
    return label_to_fieldid
end

function parse_issue_body(body::String, label_to_fieldid::Dict{String, String})
    """Parse GitHub issue form body into field_id -> value dict."""
    lines = split(body, "\n")
    responses = Dict{String, String}()
    graph_types_checked = String[]
    in_graph_types_section = false

    current_label = nothing
    current_value = String[]

    function flush()
        if current_label !== nothing
            field_id = get(label_to_fieldid, strip(current_label), nothing)
            if field_id !== nothing
                value = join(current_value, "\n")
                responses[field_id] = clean_field(value)
            end
        end
    end

    for line in lines
        # Match ### headings (field labels)
        m3 = match(r"^###\s+(.+)", line)
        if m3 !== nothing
            flush()
            in_graph_types_section = false
            current_label = strip(m3.captures[1])
            current_value = String[]
            continue
        end

        # Match ## headings (section dividers)
        m2 = match(r"^##\s+(.+)", line)
        if m2 !== nothing
            flush()
            heading = strip(m2.captures[1])
            if startswith(heading, "Graph Types Handled")
                in_graph_types_section = true
                current_label = nothing
                current_value = String[]
            elseif startswith(heading, "Additional Graph Types")
                in_graph_types_section = false
                current_label = "Additional Graph Types"
                current_value = String[]
            elseif startswith(heading, "Additional Tasks")
                in_graph_types_section = false
                current_label = "Additional Tasks / Subtasks"
                current_value = String[]
            else
                in_graph_types_section = false
                current_label = nothing
                current_value = String[]
            end
            continue
        end

        if in_graph_types_section
            # Parse checked checkboxes: "- [x] keyword — description"
            m_cb = match(r"^\s*-\s*\[x\]\s*(.+)", line)
            if m_cb !== nothing
                full_label = strip(m_cb.captures[1])
                keyword = split(full_label, " — ")[1]
                push!(graph_types_checked, strip(keyword))
            end
        elseif current_label !== nothing
            push!(current_value, line)
        end
    end
    flush()

    # Add collected graph types
    if !isempty(graph_types_checked)
        responses["graph-types"] = join(graph_types_checked, "\n")
    end

    return responses
end

function main()
    vocab_path = get(ENV, "VOCAB_PATH", "_websiteadmin/config/taskview.fields.yaml")
    graphtype_csv_path = get(ENV, "GRAPHTYPE_CSV_PATH", "_websiteadmin/config/graphtype_keywords.csv")
    issue_body_file = get(ENV, "ISSUE_BODY_FILE", "")
    template_path = ".github/ISSUE_TEMPLATE/new-software.yml"

    fields = load_vocabulary(vocab_path)
    graphtype_keywords = load_graphtype_keywords(graphtype_csv_path)
    leaf_tasks, parent_to_children, field_to_heading = build_task_hierarchy(fields)

    # Parse issue body
    if isempty(issue_body_file) || !isfile(issue_body_file)
        @error "ISSUE_BODY_FILE not set or file not found"
        exit(1)
    end
    body = read(issue_body_file, String)
    label_to_fieldid = load_label_to_fieldid(template_path)
    responses = parse_issue_body(body, label_to_fieldid)

    # Helper to get field value
    get_field(field_id::String) = clean_field(get(responses, field_id, ""))

    # Read required fields
    title = get_field("software-title")
    message = get_field("one-line-message")
    sw_type = get_field("software-type")
    url = get_field("url")
    version = get_field("version")
    date_released = get_field("release-date")
    registered_str = lowercase(get_field("registered"))
    uuid_raw = get_field("uuid")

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
    abstract_text = get_field("abstract")
    source_url = get_field("source-url")
    date_updated = get_field("date-updated")
    authors = parse_authors(get_field("authors"))

    # Read graph types from checkboxes
    graph_types_raw = get_field("graph-types")
    graph_types = String[]
    if !isempty(graph_types_raw)
        for gt in split(graph_types_raw, r"[\n,]+")
            gt = strip(gt)
            !isempty(gt) && push!(graph_types, gt)
        end
    end

    # Read additional graph types from open-ended field
    graph_types_open_raw = get_field("graph-types-open")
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
    additional_tasks = get_field("additional-tasks")

    # Build task block dynamically from vocabulary
    task_blocks = String[]
    for (parent_field, children) in parent_to_children
        child_lines = String[]
        for child_field in children
            sub_desc = get_field(child_field)
            if !isempty(sub_desc)
                push!(child_lines, "    - $(child_field): $(escape_yaml_str(sub_desc))")
            end
        end
        if !isempty(child_lines)
            push!(task_blocks, "  - $(parent_field):\n" * join(child_lines, "\n"))
        end
    end

    # Also handle standalone leaf tasks (those with heading but no parent)
    all_child_fields = Set{String}()
    for children in values(parent_to_children)
        union!(all_child_fields, children)
    end
    for (leaf_field, leaf_info) in leaf_tasks
        if leaf_field ∉ all_child_fields
            sub_desc = get_field(leaf_field)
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
    write_github_env("GRAPH_TYPES_OPEN", join(graph_types_open, ", "))

    println("Generated $(normalized_rel_path)")
end

main()