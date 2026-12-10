"Render a trusted, local Otera template using the project's Quarto-safe delimiters."
function render_template(path::AbstractString, context::AbstractDict{Symbol})::String
    config = Dict{String, Union{String, Bool}}(
        "expression_block_start" => "{{{",
        "expression_block_end" => "}}}",
        "control_block_start" => "{{%",
        "control_block_end" => "%}}",
        "comment_block_start" => "{{#",
        "comment_block_end" => "#}}",
        "autoescape" => false,
        "autospace" => false,
        "lstrip_blocks" => false,
        "trim_blocks" => true,
        "dir" => dirname(abspath(path)),
    )
    try
        template = Template(path; config = config)
        return Base.invokelatest(template; init = context)
    catch err
        throw(ArgumentError("$path: template rendering failed: $(sprint(showerror, err))"))
    end
end

"Count publication markers and remove them without changing surrounding Markdown."
function extract_publication(body::AbstractString, records::AbstractVector{<:PackageRecord})::Tuple{String, Set{String}}
    known = Set(record.id for record in records)
    published = Set{String}()
    pattern = r"<!-- packageviews:([A-Za-z0-9_][A-Za-z0-9_.-]*) -->"
    for match in eachmatch(pattern, body)
        id = String(match.captures[1])
        id in known || throw(ArgumentError("Body template emitted an unknown package identifier '$id'"))
        push!(published, id)
    end
    return replace(body, pattern => ""), published
end

"Normalize line endings and the final newline, preserving intentional internal whitespace."
function normalize_document(text::AbstractString)::String
    return rstrip(replace(text, "\r\n" => "\n", "\r" => "\n"), '\n') * "\n"
end

function format_timestamp(value::DateTime)::String
    return format(value, dateformat"yyyy-mm-ddTHH:MM:SS")
end

"Build the complete document before writing; the caller supplies the timestamp."
function generate_document(
        records::AbstractVector{<:PackageRecord}, fields::AbstractVector{FieldSpec},
        body_template::AbstractString, frontmatter_template::AbstractString,
        date_generated::DateTime,
    )::String
    view = prepare_view(records, fields)
    context = Dict{Symbol, Any}(
        :packages => view.packages,
        :sections => view.sections,
        :review => view.review,
        :fields => fields,
        :inventory_count => length(records),
        :date_generated => format_timestamp(date_generated),
    )
    body, published = extract_publication(render_template(body_template, context), records)
    listing = package_listing(records, published)
    context[:package_listing] = listing
    frontmatter_text = render_template(frontmatter_template, context)
    startswith(strip(frontmatter_text), "---") &&
        throw(ArgumentError("$frontmatter_template: omit YAML document fences"))
    frontmatter = parse_yaml_mapping(frontmatter_text, frontmatter_template)
    # Removing reserved keys before appending gives them a fixed position.
    delete!(frontmatter, "date-generated")
    delete!(frontmatter, "package-listing")
    frontmatter["date-generated"] = format_timestamp(date_generated)
    frontmatter["package-listing"] = listing
    return normalize_document("---\n" * YAML.write(frontmatter) * "---\n\n" * lstrip(body, '\n'))
end

"Remove only the generated timestamp line for --check; every other byte still matters."
function without_generation_date(document::AbstractString)::String
    parts = split(document, "\n---\n"; limit = 2)
    length(parts) == 2 && startswith(parts[1], "---\n") ||
        throw(ArgumentError("Existing output has no YAML front matter"))
    metadata = parse_yaml_mapping(parts[1][5:end], "existing output front matter")
    haskey(metadata, "date-generated") || throw(ArgumentError("Existing output has no date-generated"))
    header = replace(parts[1], r"(?m)^date-generated: [^\n]*(?:\n|$)" => "")
    return header * "\n---\n" * parts[2]
end
