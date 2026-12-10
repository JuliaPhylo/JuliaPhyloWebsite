"An ordered vocabulary node; heading-bearing nodes are task sections."
struct FieldSpec
    field::String
    description::String
    heading::Union{Nothing, String}
    aliases::Vector{String}
    children::Vector{FieldSpec}
end

struct TaskAssignment
    field::String
    description::Union{Nothing, String}
end

"Validated inventory data, with the original YAML mapping available to templates."
struct PackageRecord{M <: AbstractDict}
    id::String
    title::String
    kind::String
    description::Union{Nothing, String}
    url::String
    version::Union{Nothing, String}
    date_released::Union{Nothing, String}
    date_updated::Union{Nothing, String}
    date_curated::String
    registered::Bool
    uuid::String
    tasks::Vector{TaskAssignment}
    source_url::Union{Nothing, String}
    metadata::M
end

"One occurrence of a package, with Markdown-safe display values."
struct PackageEntry{R <: PackageRecord}
    record::R
    link::String
    marker::String
    description::String
    badges::String
    activity::String
    review_reasons::Vector{String}
    review_summary::String
end

struct TaskSection{R <: PackageRecord}
    field::String
    heading::String
    heading_prefix::String
    anchor::String
    alias_anchors::Vector{String}
    description::String
    entries::Vector{PackageEntry{R}}
    is_leaf::Bool
end

struct PreparedView{R <: PackageRecord}
    packages::Vector{PackageEntry{R}}
    sections::Vector{TaskSection{R}}
    review::Vector{PackageEntry{R}}
end

struct GenerationOptions
    output::String
    data_source::String
    fields_config::String
    body_template::String
    frontmatter_template::String
    date_generated::DateTime
    check::Bool
    log_level::LogLevel
end
