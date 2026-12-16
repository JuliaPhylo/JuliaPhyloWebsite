#!/usr/bin/env julia

using YAML
using CSV
using DataFrames

const VOCAB_PATH = "_websiteadmin/config/taskview.fields.yaml"
const GRAPHTYPE_CSV_PATH = "_websiteadmin/config/graphtype_keywords.csv"
const OUTPUT_PATH = ".github/ISSUE_TEMPLATE/software.yml"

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
    descriptions = Dict(zip(df.keyword, df.description))
    return keywords, descriptions
end

function collect_leaf_tasks(fields::Vector{VocabField})
    leaves = VocabField[]
    for f in fields
        if f.task_view_heading !== nothing && isempty(f.children)
            push!(leaves, f)
        end
        append!(leaves, collect_leaf_tasks(f.children))
    end
    return leaves
end

function collect_parent_tasks(fields::Vector{VocabField})
    parents = Tuple{String, String, Vector{VocabField}}[]  # (field_key, heading, children)
    for f in fields
        if f.task_view_heading !== nothing && !isempty(f.children)
            push!(parents, (f.field, f.task_view_heading, f.children))
        end
        append!(parents, collect_parent_tasks(f.children))
    end
    return parents
end

function collect_standalone_leaf_tasks(fields::Vector{VocabField})
    standalone = VocabField[]
    for f in fields
        if f.task_view_heading !== nothing && isempty(f.children) && f.field != "graphtype"
            push!(standalone, f)
        end
    end
    return standalone
end

function escape_yaml_string(s::String)
    s = replace(s, "\"" => "\\\"")
    s = replace(s, "\n" => "\\n")
    return s
end

# ---------------------------------------------------------------------------
# Static body-section generators (return vectors of body-element Dicts)
# ---------------------------------------------------------------------------

function static_header_elements()
    return [
        Dict("type" => "markdown",
             "attributes" => Dict("value" => "## Software Information\nPlease provide details about the software you'd like to add to the Julia Phylogenetics task view.")),
        Dict("type" => "input", "id" => "software-title",
             "attributes" => Dict(
                 "label" => "Software Title",
                 "description" => "Full software name. Use .jl suffix for packages (e.g., MyPackage.jl) or _jll suffix for JLL wrappers (e.g., MyPackage_jll).",
                 "placeholder" => "MyPackage.jl"),
             "validations" => Dict("required" => true)),
        Dict("type" => "textarea", "id" => "one-line-message",
             "attributes" => Dict(
                 "label" => "One-line Message",
                 "description" => "Brief description of what the software does",
                 "placeholder" => "A package for doing phylogenetics..."),
             "validations" => Dict("required" => true)),
        Dict("type" => "dropdown", "id" => "software-type",
             "attributes" => Dict(
                 "label" => "Software Type",
                 "description" => "Is this a Julia package or a JLL wrapper?",
                 "options" => ["package", "jll"]),
             "validations" => Dict("required" => true)),
        Dict("type" => "input", "id" => "url",
             "attributes" => Dict(
                 "label" => "URL where the software is located",
                 "description" => "Canonical software URL (GitHub repo, website, etc.)",
                 "placeholder" => "https://github.com/user/MyPackage.jl"),
             "validations" => Dict("required" => true)),
        Dict("type" => "input", "id" => "version",
             "attributes" => Dict(
                 "label" => "Version",
                 "description" => "Recorded software version",
                 "placeholder" => "1.2.0"),
             "validations" => Dict("required" => true)),
        Dict("type" => "input", "id" => "release-date",
             "attributes" => Dict(
                 "label" => "Release Date",
                 "description" => "Date the software was released (yyyy-mm-dd). Use 0000-00-00 if not officially released.",
                 "placeholder" => "2024-01-15"),
             "validations" => Dict("required" => true)),
        Dict("type" => "dropdown", "id" => "registered",
             "attributes" => Dict(
                 "label" => "Registered in General Julia Registry?",
                 "description" => "Is the software in the Julia General registry?",
                 "options" => ["true", "false"]),
             "validations" => Dict("required" => true)),
        Dict("type" => "input", "id" => "uuid",
             "attributes" => Dict(
                 "label" => "UUID",
                 "description" => "Package UUID (required if registered=true)",
                 "placeholder" => "12345678-1234-1234-1234-123456789012"),
             "validations" => Dict("required" => false)),
        Dict("type" => "markdown",
             "attributes" => Dict("value" => "## Optional Metadata")),
        Dict("type" => "textarea", "id" => "abstract",
             "attributes" => Dict(
                 "label" => "Abstract",
                 "description" => "Brief summary of what the software does (~50 words max)",
                 "placeholder" => "Detailed description...")),
        Dict("type" => "input", "id" => "source-url",
             "attributes" => Dict(
                 "label" => "Source URL (for JLLs)",
                 "description" => "Original source URL for binary wrappers",
                 "placeholder" => "https://github.com/original/repo")),
        Dict("type" => "input", "id" => "date-updated",
             "attributes" => Dict(
                 "label" => "Date Updated",
                 "description" => "Date of last codebase update (yyyy-mm-dd)",
                 "placeholder" => "2024-12-01")),
        Dict("type" => "textarea", "id" => "authors",
             "attributes" => Dict(
                 "label" => "Authors",
                 "description" => "Comma or newline separated author names",
                 "placeholder" => "Jane Doe, John Smith")),
    ]
end

function static_mid_elements()
    # Elements between the task block and the graph block (kept static).
    return [
        Dict("type" => "markdown",
             "attributes" => Dict("value" => "## Additional Tasks / Subtasks\nIf your software performs tasks or subtasks not listed above, describe them here. Use one line per task. Format: \"Task category: Description of what the software does\"")),
        Dict("type" => "textarea", "id" => "additional-tasks",
             "attributes" => Dict(
                 "label" => "Additional Tasks / Subtasks",
                 "description" => "Enter any tasks or subtasks not covered by the vocabulary above, one per line",
                 "placeholder" => "e.g., Custom tree reconciliation method; handles phylogenetic networks with branch lengths..."),
             "validations" => Dict("required" => false)),
        Dict("type" => "markdown",
             "attributes" => Dict("value" => "## Graph Types Handled\nSelect the types of graphs the software can handle from the standard vocabulary below.")),
    ]
end

function static_tail_elements()
    return [
        Dict("type" => "markdown",
             "attributes" => Dict("value" => "## Additional Graph Types\nIf your software handles graph types not in the standard vocabulary above, list them here as a comma-separated list.")),
        Dict("type" => "input", "id" => "graph-types-open",
             "attributes" => Dict(
                 "label" => "Additional Graph Types",
                 "description" => "Comma-separated list of custom graph types not in the standard vocabulary",
                 "placeholder" => "e.g., phylogenetic-forest, gene-tree, custom-network-type"),
             "validations" => Dict("required" => false)),
    ]
end

# ---------------------------------------------------------------------------
# Dynamic body-section generators (return vectors of body-element Dicts)
# ---------------------------------------------------------------------------

function build_task_block_elements(parent_tasks, standalone_tasks)
    elements = Dict[]

    push!(elements, Dict(
        "type" => "markdown",
        "attributes" => Dict(
            "value" => "## Tasks and Subtasks\nSelect the tasks your software performs. Each section below corresponds to a task category from the Phylogenetics task view vocabulary. Enter a description for each task your software handles.\n\nLeave a text entry area blank if that task/subtask does not apply to your software."
        )
    ))

    for (parent_key, parent_heading, children) in parent_tasks
        push!(elements, Dict(
            "type" => "markdown",
            "attributes" => Dict("value" => "### $(escape_yaml_string(parent_heading))")
        ))
        for child in children
            push!(elements, Dict(
                "type" => "textarea",
                "id" => child.field,
                "attributes" => Dict(
                    "label" => escape_yaml_string(child.task_view_heading),
                    "description" => escape_yaml_string(child.description),
                    "placeholder" => "Enter description if this software performs this task..."
                ),
                "validations" => Dict("required" => false)
            ))
        end
    end

    for task in standalone_tasks
        push!(elements, Dict(
            "type" => "markdown",
            "attributes" => Dict("value" => "### $(escape_yaml_string(task.task_view_heading))")
        ))
        push!(elements, Dict(
            "type" => "textarea",
            "id" => task.field,
            "attributes" => Dict(
                "label" => escape_yaml_string(task.task_view_heading),
                "description" => escape_yaml_string(task.description),
                "placeholder" => "Enter description if this software performs this task..."
            ),
            "validations" => Dict("required" => false)
        ))
    end

    return elements
end

function build_graph_checkbox_element(graphtype_keywords, graphtype_descriptions)
    options = Dict[]
    for kw in graphtype_keywords
        desc = get(graphtype_descriptions, kw, "")
        label = isempty(desc) ? kw : "$kw — $desc"
        push!(options, Dict("label" => escape_yaml_string(label)))
    end

    return Dict(
        "type" => "checkboxes",
        "id" => "graph-types",
        "attributes" => Dict(
            "label" => "Graph Types Handled",
            "description" => "Select all graph types the software supports from the standard vocabulary",
            "options" => options
        )
    )
end

# ---------------------------------------------------------------------------
# Serialization of a single body element Dict to YAML lines (2-space base indent)
# ---------------------------------------------------------------------------

yaml_bool(v::Bool) = v ? "true" : "false"
yaml_bool(v) = string(v)

function attr_line(k::String, v, indent::Int)
    pad = " "^indent
    if k == "value"
        return "$(pad)$(k): |\n$(pad)  $(replace(v, "\n" => "\n$(pad)  "))"
    elseif k == "options"
        lines = String["$(pad)$(k):"]
        for opt in v
            if isa(opt, AbstractDict)
                push!(lines, "$(pad)  - label: \"$(escape_yaml_string(opt["label"]))\"")
            else
                push!(lines, "$(pad)  - $(opt)")
            end
        end
        return join(lines, "\n")
    else
        return "$(pad)$(k): \"$(v)\""
    end
end

function serialize_elem(elem::Dict, base_indent::Int=2)
    lines = String[]
    pad = " "^base_indent
    push!(lines, "$(pad)- type: $(elem["type"])")
    if haskey(elem, "id")
        push!(lines, "$(pad)  id: $(elem["id"])")
    end
    if haskey(elem, "attributes")
        push!(lines, "$(pad)  attributes:")
        attrs = elem["attributes"]
        ordered_keys = ["label", "description", "placeholder", "value", "options"]
        for k in ordered_keys
            if haskey(attrs, k)
                push!(lines, attr_line(k, attrs[k], base_indent + 4))
            end
        end
        for k in keys(attrs)
            if !(k in ordered_keys)
                push!(lines, attr_line(k, attrs[k], base_indent + 4))
            end
        end
    end
    if haskey(elem, "validations")
        push!(lines, "$(pad)  validations:")
        for k in keys(elem["validations"])
            push!(lines, "$(pad)    $(k): $(yaml_bool(elem["validations"][k]))")
        end
    end
    return join(lines, "\n")
end

# ---------------------------------------------------------------------------
# String-based partial regeneration
# ---------------------------------------------------------------------------

function split_body_elements(body_str::String)
    lines = split(body_str, "\n")
    elements = String[]
    current = String[]
    for line in lines
        if occursin(r"^  - type:", line)
            if !isempty(current)
                push!(elements, join(current, "\n"))
            end
            current = [line]
        else
            push!(current, line)
        end
    end
    if !isempty(current)
        push!(elements, join(current, "\n"))
    end
    return elements
end

function find_marker(elems::Vector{String}, needle::String)
    return findfirst(e -> occursin(needle, e), elems)
end

function regenerate_body(elems::Vector{String},
                         task_block_elems::Vector{String},
                         graph_cb_elem::String)
    i_tasks_intro = find_marker(elems, "## Tasks and Subtasks")
    i_add_tasks_intro = find_marker(elems, "## Additional Tasks / Subtasks")
    i_graph_cb = find_marker(elems, "id: graph-types\n")
    i_add_graph_intro = find_marker(elems, "## Additional Graph Types")

    if i_tasks_intro === nothing || i_add_tasks_intro === nothing ||
       i_graph_cb === nothing || i_add_graph_intro === nothing
        return nothing
    end

    new_elems = String[]
    # Static elements before the task block intro
    append!(new_elems, elems[1:i_tasks_intro-1])
    # Regenerated task block (intro + subsections)
    append!(new_elems, task_block_elems)
    # Static elements from Additional Tasks intro up to (but not incl.) graph checkboxes
    append!(new_elems, elems[i_add_tasks_intro:i_graph_cb-1])
    # Regenerated graph checkboxes
    push!(new_elems, graph_cb_elem)
    # Static elements from Additional Graph Types intro to end
    append!(new_elems, elems[i_add_graph_intro:end])

    return new_elems
end

function header_lines()
    return [
        "name: \"Software Submission\"",
        "description: \"Submit a new Julia package or JLL for the Phylogenetics task view\"",
        "title: \"[Software] \"",
        "labels: [\"software-submission\"]",
        "body:",
    ]
end

function build_full_body_elements(parent_tasks, standalone_tasks,
                                  graphtype_keywords, graphtype_descriptions)
    elems = Dict[]
    append!(elems, static_header_elements())
    append!(elems, build_task_block_elements(parent_tasks, standalone_tasks))
    append!(elems, static_mid_elements())
    push!(elems, build_graph_checkbox_element(graphtype_keywords, graphtype_descriptions))
    append!(elems, static_tail_elements())
    return elems
end

function generate_issue_template()
    fields = load_vocabulary(VOCAB_PATH)
    graphtype_keywords, graphtype_descriptions = load_graphtype_keywords(GRAPHTYPE_CSV_PATH)
    parent_tasks = collect_parent_tasks(fields)
    standalone_tasks = collect_standalone_leaf_tasks(fields)

    task_block_dicts = build_task_block_elements(parent_tasks, standalone_tasks)
    task_block_elems = [serialize_elem(e) for e in task_block_dicts]
    graph_cb_elem = serialize_elem(build_graph_checkbox_element(graphtype_keywords, graphtype_descriptions))

    if isfile(OUTPUT_PATH)
        content = read(OUTPUT_PATH, String)
        marker = "body:\n"
        idx = findfirst(marker, content)
        if idx !== nothing
            header = content[1:idx.stop]
            body_str = content[idx.stop+1:end]
            elems = split_body_elements(body_str)
            new_elems = regenerate_body(elems, task_block_elems, graph_cb_elem)
            if new_elems !== nothing
                new_body = join(new_elems, "\n")
                mkpath(dirname(OUTPUT_PATH))
                write(OUTPUT_PATH, header * new_body)
                println("Partially regenerated $(OUTPUT_PATH)")
                return
            end
        end
    end

    # Full generation (first run or markers missing)
    full_elems = build_full_body_elements(parent_tasks, standalone_tasks,
                                          graphtype_keywords, graphtype_descriptions)
    body_elems = [serialize_elem(e) for e in full_elems]
    mkpath(dirname(OUTPUT_PATH))
    open(OUTPUT_PATH, "w") do io
        for line in header_lines()
            println(io, line)
        end
        for (i, elem_str) in enumerate(body_elems)
            if i > 1
                println(io)
            end
            println(io, elem_str)
        end
    end
    println("Generated $(OUTPUT_PATH)")
end

generate_issue_template()
