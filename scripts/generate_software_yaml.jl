# scripts/generate_software_yaml.jl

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

function parse_issue_sections(body::AbstractString)
    sections = Dict{String,String}()
    current_label = nothing
    current_lines = String[]

    for raw_line in split(body, r"\r?\n")
        m = match(r"^###\s+(.+)$", raw_line)
        if m !== nothing
            if current_label !== nothing
                sections[current_label] = strip(join(current_lines, "\n"))
            end
            current_label = strip(m.captures[1])
            empty!(current_lines)
        elseif current_label !== nothing
            push!(current_lines, raw_line)
        end
    end

    if current_label !== nothing
        sections[current_label] = strip(join(current_lines, "\n"))
    end

    return sections
end

function parse_checkboxes(raw::AbstractString)
    selected = String[]
    for line in split(raw, r"\r?\n")
        m = match(r"^\s*-\s*\[[xX]\]\s+(.+)$", line)
        if m !== nothing
            push!(selected, strip(m.captures[1]))
        end
    end
    return selected
end

function parse_subtasks(raw::AbstractString)
    items = Tuple{String,String}[]
    for line in split(raw, r"\r?\n")
        s = strip(line)
        isempty(s) && continue
        # Matches: subtask-name: "description" or subtask-name: description
        m = match(r"^`?([a-z0-9\-]+)`?\s*:\s*(.+)$", s)
        if m !== nothing
            key = strip(m.captures[1])
            desc = strip(m.captures[2])
            if startswith(desc, "\"") && endswith(desc, "\"") && length(desc) >= 2
                desc = desc[2:prevind(desc, lastindex(desc))]
            end
            push!(items, (key, desc))
        end
    end
    return items
end

function parse_authors(raw::AbstractString)
    # Supports comma-separated or newline-separated author names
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
    # Strips trailing .jl if present or keeps clean stem + .yaml (e.g. SNaQ.jl -> SNaQ.yaml)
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

function main()
    issue_body = get(ENV, "ISSUE_BODY", "")
    if isempty(strip(issue_body))
        @error "ISSUE_BODY is empty."
        exit(1)
    end

    fields = parse_issue_sections(issue_body)
    get_val(label) = clean_field(get(fields, label, ""))

    title = get_val("Software Title")
    message = get_val("One-line Message")
    sw_type = get_val("Software Type")
    url = get_val("URL where the software is located")
    version = get_val("Version")
    date_released = get_val("Release Date")
    registered_str = lowercase(get_val("Registered in General Julia Registry?"))
    uuid_raw = get_val("UUID")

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

    task_map = [
        ("Phylogenies", "phylogenies"),
        ("Data for phylogenetics", "data-for-phylogenetics"),
        ("Phylogeny building", "phylogeny-building"),
        ("Phylogenetic comparative methods", "phylogenetic-comparative-methods"),
        ("Phylogenetics in specific fields", "phylogenetics-in-specific-fields"),
        ("Interactions with external resources", "interact-with-external-resources"),
    ]

    task_blocks = String[]
    for (label, yaml_key) in task_map
        raw_task = get_val(label)
        isempty(raw_task) && continue
        subtasks = parse_subtasks(raw_task)
        isempty(subtasks) && continue

        lines = ["  - $(yaml_key):"]
        for (sub_key, sub_desc) in subtasks
            push!(lines, "    - $(sub_key): $(escape_yaml_str(sub_desc))")
        end
        push!(task_blocks, join(lines, "\n"))
    end

    graphtypes = parse_checkboxes(get_val("Graph Types Handled"))
    abstract_text = get_val("Abstract")
    source_url = get_val("Source URL")
    date_updated = get_val("Date Updated")
    authors = parse_authors(get_val("Authors"))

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
    if !isempty(graphtypes)
        push!(out_lines, "graphtype:")
        for gt in graphtypes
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

    println("Generated $(normalized_rel_path)")
end

main()