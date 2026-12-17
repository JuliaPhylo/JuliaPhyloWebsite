#!/usr/bin/env julia

using YAML
using CSV
using DataFrames

const VOCAB_PATH = "_websiteadmin/config/taskview.fields.yaml"
const GRAPHTYPE_CSV_PATH = "_websiteadmin/config/graphtype_keywords.csv"
const OUTPUT_PATH = ".github/ISSUE_TEMPLATE/new-software.yml"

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
        # Only consider top-level fields that have a heading but no children
        # Exclude graphtype since it's handled separately via CSV
        if f.task_view_heading !== nothing && isempty(f.children) && f.field != "graphtype"
            push!(standalone, f)
        end
        # Don't recurse into children - those are handled by parent_tasks
    end
    return standalone
end

function escape_yaml_string(s::String)
    s = replace(s, "\"" => "\\\"")
    s = replace(s, "\n" => "\\n")
    return s
end

function generate_issue_template()
    fields = load_vocabulary(VOCAB_PATH)
    graphtype_keywords, graphtype_descriptions = load_graphtype_keywords(GRAPHTYPE_CSV_PATH)
    leaf_tasks = collect_leaf_tasks(fields)
    parent_tasks = collect_parent_tasks(fields)
    standalone_tasks = collect_standalone_leaf_tasks(fields)

    io = IOBuffer()

    println(io, "name: \"New software submission\"")
    println(io, "description: \"Submit a new Julia package or JLL for the Phylogenetics task view\"")
    println(io, "title: \"[Software] \"")
    println(io, "labels: [\"new-software-submission\"]")
    println(io, "body:")
    println(io, "  - type: markdown")
    println(io, "    attributes:")
    println(io, "      value: |")
    println(io, "        ## Software Information")
    println(io, "        Please provide details about the software you'd like to add to the Julia Phylogenetics task view.")
    println(io, "")
    println(io, "  - type: input")
    println(io, "    id: software-title")
    println(io, "    attributes:")
    println(io, "      label: \"Software Title\"")
    println(io, "      description: \"Full software name. Use .jl suffix for packages (e.g., MyPackage.jl) or _jll suffix for JLL wrappers (e.g., MyPackage_jll).\"")
    println(io, "      placeholder: \"MyPackage.jl\"")
    println(io, "    validations:")
    println(io, "      required: true")
    println(io, "")
    println(io, "  - type: textarea")
    println(io, "    id: one-line-message")
    println(io, "    attributes:")
    println(io, "      label: \"One-line Message\"")
    println(io, "      description: \"Brief description of what the software does\"")
    println(io, "      placeholder: \"A package for doing phylogenetics...\"")
    println(io, "    validations:")
    println(io, "      required: true")
    println(io, "")
    println(io, "  - type: dropdown")
    println(io, "    id: software-type")
    println(io, "    attributes:")
    println(io, "      label: \"Software Type\"")
    println(io, "      description: \"Is this a Julia package or a JLL wrapper?\"")
    println(io, "      options:")
    println(io, "        - package")
    println(io, "        - jll")
    println(io, "    validations:")
    println(io, "      required: true")
    println(io, "")
    println(io, "  - type: input")
    println(io, "    id: url")
    println(io, "    attributes:")
    println(io, "      label: \"URL where the software is located\"")
    println(io, "      description: \"Canonical software URL (GitHub repo, website, etc.)\"")
    println(io, "      placeholder: \"https://github.com/user/MyPackage.jl\"")
    println(io, "    validations:")
    println(io, "      required: true")
    println(io, "")
    println(io, "  - type: input")
    println(io, "    id: version")
    println(io, "    attributes:")
    println(io, "      label: \"Version\"")
    println(io, "      description: \"Recorded software version\"")
    println(io, "      placeholder: \"1.2.0\"")
    println(io, "    validations:")
    println(io, "      required: true")
    println(io, "")
    println(io, "  - type: input")
    println(io, "    id: release-date")
    println(io, "    attributes:")
    println(io, "      label: \"Release Date\"")
    println(io, "      description: \"Date the software was released (yyyy-mm-dd). Use 0000-00-00 if not officially released.\"")
    println(io, "      placeholder: \"2024-01-15\"")
    println(io, "    validations:")
    println(io, "      required: true")
    println(io, "")
    println(io, "  - type: dropdown")
    println(io, "    id: registered")
    println(io, "    attributes:")
    println(io, "      label: \"Registered in General Julia Registry?\"")
    println(io, "      description: \"Is the software in the Julia General registry?\"")
    println(io, "      options:")
    println(io, "        - \"true\"")
    println(io, "        - \"false\"")
    println(io, "    validations:")
    println(io, "      required: true")
    println(io, "")
    println(io, "  - type: input")
    println(io, "    id: uuid")
    println(io, "    attributes:")
    println(io, "      label: \"UUID\"")
    println(io, "      description: \"Package UUID (required if registered=true)\"")
    println(io, "      placeholder: \"12345678-1234-1234-1234-123456789012\"")
    println(io, "    validations:")
    println(io, "      required: false")
    println(io, "")

    println(io, "  - type: markdown")
    println(io, "    attributes:")
    println(io, "      value: |")
    println(io, "        ## Optional Metadata")
    println(io, "")
    println(io, "  - type: textarea")
    println(io, "    id: abstract")
    println(io, "    attributes:")
    println(io, "      label: \"Abstract\"")
    println(io, "      description: \"Brief summary of what the software does (~50 words max)\"")
    println(io, "      placeholder: \"Detailed description...\"")
    println(io, "")
    println(io, "  - type: input")
    println(io, "    id: source-url")
    println(io, "    attributes:")
    println(io, "      label: \"Source URL (for JLLs)\"")
    println(io, "      description: \"Original source URL for binary wrappers\"")
    println(io, "      placeholder: \"https://github.com/original/repo\"")
    println(io, "")
    println(io, "  - type: input")
    println(io, "    id: date-updated")
    println(io, "    attributes:")
    println(io, "      label: \"Date Updated\"")
    println(io, "      description: \"Date of last codebase update (yyyy-mm-dd)\"")
    println(io, "      placeholder: \"2024-12-01\"")
    println(io, "")
    println(io, "  - type: textarea")
    println(io, "    id: authors")
    println(io, "    attributes:")
    println(io, "      label: \"Authors\"")
    println(io, "      description: \"Comma or newline separated author names\"")
    println(io, "      placeholder: \"Jane Doe, John Smith\"")
    println(io, "")

    # Tasks and Subtasks section
    println(io, "  - type: markdown")
    println(io, "    attributes:")
    println(io, "      value: |")
    println(io, "        ## Tasks and Subtasks")
    println(io, "        Select the tasks your software performs. Each section below corresponds to a task category from the Phylogenetics task view vocabulary. Enter a description for each task your software handles.")
    println(io, "")

    for (parent_key, parent_heading, children) in parent_tasks
        println(io, "  - type: markdown")
        println(io, "    attributes:")
        println(io, "      value: |")
        println(io, "        ### $(escape_yaml_string(parent_heading))")
        println(io, "")
        for child in children
            println(io, "  - type: textarea")
            println(io, "    id: $(child.field)")
            println(io, "    attributes:")
            println(io, "      label: \"$(escape_yaml_string(child.task_view_heading))\"")
            println(io, "      description: \"$(escape_yaml_string(child.description))\"")
            println(io, "      placeholder: \"Enter description if this software performs this task...\"")
            println(io, "    validations:")
            println(io, "      required: false")
            println(io, "")
        end
    end

    for task in standalone_tasks
        println(io, "  - type: markdown")
        println(io, "    attributes:")
        println(io, "      value: |")
        println(io, "        ### $(escape_yaml_string(task.task_view_heading))")
        println(io, "")
        println(io, "  - type: textarea")
        println(io, "    id: $(task.field)")
        println(io, "    attributes:")
        println(io, "      label: \"$(escape_yaml_string(task.task_view_heading))\"")
        println(io, "      description: \"$(escape_yaml_string(task.description))\"")
        println(io, "      placeholder: \"Enter description if this software performs this task...\"")
        println(io, "    validations:")
        println(io, "      required: false")
        println(io, "")
    end

    # Open-ended task/subtask entry
    println(io, "  - type: markdown")
    println(io, "    attributes:")
    println(io, "      value: |")
    println(io, "        ## Additional Tasks / Subtasks")
    println(io, "        If your software performs tasks or subtasks not listed above, describe them here. Use one line per task. Format: \"Task category: Description of what the software does\"")
    println(io, "")
    println(io, "  - type: textarea")
    println(io, "    id: additional-tasks")
    println(io, "    attributes:")
    println(io, "      label: \"Additional Tasks / Subtasks\"")
    println(io, "      description: \"Enter any tasks or subtasks not covered by the vocabulary above, one per line\"")
    println(io, "      placeholder: \"e.g., Custom tree reconciliation method; handles phylogenetic networks with branch lengths...\"")
    println(io, "    validations:")
    println(io, "      required: false")
    println(io, "")

    # Graph Type Checkboxes (from CSV)
    println(io, "  - type: markdown")
    println(io, "    attributes:")
    println(io, "      value: |")
    println(io, "        ## Graph Types Handled")
    println(io, "        Select the types of graphs the software can handle from the standard vocabulary below.")
    println(io, "")
    println(io, "  - type: checkboxes")
    println(io, "    id: graph-types")
    println(io, "    attributes:")
    println(io, "      label: \"Graph Types Handled\"")
    println(io, "      description: \"Select all graph types the software supports from the standard vocabulary\"")
    println(io, "      options:")
    for kw in graphtype_keywords
        desc = get(graphtype_descriptions, kw, "")
        label = isempty(desc) ? kw : "$kw — $desc"
        println(io, "        - label: \"$(escape_yaml_string(label))\"")
    end
    println(io, "")

    # Open-ended graph type keywords
    println(io, "  - type: markdown")
    println(io, "    attributes:")
    println(io, "      value: |")
    println(io, "        ## Additional Graph Types")
    println(io, "        If your software handles graph types not in the standard vocabulary above, list them here as a comma-separated list.")
    println(io, "")
    println(io, "  - type: input")
    println(io, "    id: graph-types-open")
    println(io, "    attributes:")
    println(io, "      label: \"Additional Graph Types\"")
    println(io, "      description: \"Comma-separated list of custom graph types not in the standard vocabulary\"")
    println(io, "      placeholder: \"e.g., phylogenetic-forest, gene-tree, custom-network-type\"")
    println(io, "    validations:")
    println(io, "      required: false")
    println(io, "")

    mkpath(dirname(OUTPUT_PATH))
    write(OUTPUT_PATH, String(take!(io)))
    println("Generated $(OUTPUT_PATH)")
end

generate_issue_template()