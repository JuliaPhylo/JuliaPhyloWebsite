"Escape plain inventory prose for an inline Markdown context."
function markdown_text(value::AbstractString)::String
    text = replace(value, r"\s+" => " ")
    text = replace(text, "&" => "&amp;", "<" => "&lt;", ">" => "&gt;")
    return replace(text, r"[\\\x60*_\{\}\[\]$!|~^#]" => match -> "\\" * match)
end

function markdown_url(value::AbstractString)::String
    return replace(value, "<" => "%3C", ">" => "%3E", "\\" => "%5C", "\"" => "%22")
end

function review_reasons(record::PackageRecord)::Vector{String}
    reasons = String[]
    record.description === nothing && push!(reasons, "Missing package description")
    isempty(record.tasks) && push!(reasons, "No task assignments")
    any(task -> task.description === nothing, record.tasks) &&
        push!(reasons, "Missing task description")
    record.date_curated == "0000-00-00" && push!(reasons, "Not yet human-curated")
    return reasons
end

function prepare_entry(record::R, description::Union{Nothing, AbstractString} = record.description)::PackageEntry{R} where {R <: PackageRecord}
    marker = "<!-- packageviews:$(record.id) -->"
    link = marker * "[$(markdown_text(record.title))](<$(markdown_url(record.url))>)"
    badges  = (isnothing(record.date_released) ? "" : " [$(record.date_released)]{.package-date}")
    badges *= record.kind == "jll" ? " [binary wrapper]{.package-kind}" : ""
    occursin(r"^https?://github\.com/JuliaPhylo/"i, record.url) &&
        (badges *= " [JuliaPhylo]{.package-kind}")
    activity = record.date_updated === nothing || record.date_updated == "0000-00-00" ?
        "" : "Recorded code update: $(record.date_updated)."
    reasons = review_reasons(record)
    return PackageEntry(
        record, link, marker,
        description === nothing ? "" : markdown_text(description),
        badges, activity, reasons, isempty(reasons) ? "" : join(reasons, ". ") * ".",
    )
end

function prepare_sections(fields::AbstractVector{FieldSpec}, records::AbstractVector{R}, level::Int = 2)::Vector{TaskSection{R}} where {R <: PackageRecord}
    sections = TaskSection{R}[]
    for field in fields
        field.heading === nothing && continue
        level <= 6 || throw(ArgumentError("Task hierarchy exceeds Markdown's six heading levels"))
        entries = PackageEntry{R}[
            prepare_entry(record, task.description) for record in records
                for task in record.tasks if task.field == field.field
        ]
        push!(
            sections, TaskSection(
                field.field, markdown_text(field.heading), repeat("#", level),
                "{#$(field.field)}", ["[]{#$alias}" for alias in field.aliases],
                markdown_text(field.description), entries, isempty(field.children),
            )
        )
        append!(sections, prepare_sections(field.children, records, level + 1))
    end
    return sections
end

function prepare_view(records::AbstractVector{R}, fields::AbstractVector{FieldSpec})::PreparedView{R} where {R <: PackageRecord}
    entries = prepare_entry.(records)
    return PreparedView(
        entries, prepare_sections(fields, records),
        filter(entry -> !isempty(entry.review_reasons), entries)
    )
end

"All breakdowns describe the inventory; publication counts describe distinct emitted records."
function package_listing(records::AbstractVector{<:PackageRecord}, published::AbstractSet{String})::OrderedDict
    inventory = length(records)
    assigned = count(record -> !isempty(record.tasks), records)
    described = count(record -> record.description !== nothing, records)
    return OrderedDict(
        "number-of-packages" => inventory,
        "number-of-packages-in-inventory" => inventory,
        "number-of-unique-packages-published" => length(published),
        "number-of-packages-not-published" => inventory - length(published),
        "by-type" => OrderedDict(
            "package" => count(record -> record.kind == "package", records),
            "jll" => count(record -> record.kind == "jll", records),
        ),
        "by-task-assignment" => OrderedDict("assigned" => assigned, "unassigned" => inventory - assigned),
        "by-description" => OrderedDict("present" => described, "missing" => inventory - described),
    )
end
