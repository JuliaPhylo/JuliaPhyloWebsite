function fixture_record(title::AbstractString, number::Int)::OrderedDict
    return OrderedDict(
        "title" => title,
        "type" => "package",
        "message" => "A description.",
        "url" => "https://example.org/$number",
        "version" => "1.0.0",
        "date-released" => "2026-01-01",
        "registered" => true,
        "uuid" => "00000000-0000-0000-0000-$(lpad(number, 12, '0'))",
        "task" => [Dict("phylogenies" => [Dict("read-phylogenies" => "Reads trees.")])],
        "date-curated" => "2026-12-01",
    )
end

function with_inventory(f::Function)
    return mktempdir() do directory
        alpha = fixture_record("Alpha.jl", 1)
        alpha["date-updated"] = "2020-01-02"
        alpha["task"] = [only(alpha["task"]), Dict("interact-with-external-resources" => "Uses an external program.")]
        beta = fixture_record("beta_jll.jl", 2)
        beta["type"] = "jll"
        beta["date-curated"] = "0000-00-00"
        beta["task"] = [Dict("phylogenies" => [Dict("read-phylogenies" => nothing)])]
        gamma = fixture_record("Gamma.jl", 3)
        gamma["message"] = nothing
        gamma["task"] = []
        gamma["version"] = nothing
        gamma["date-released"] = nothing
        # Deliberately write in nonalphabetical order.
        for (id, record) in [("Gamma", gamma), ("beta_jll", beta), ("Alpha", alpha)]
            YAML.write_file(joinpath(directory, "$id.yaml"), record)
        end
        return f(directory)
    end
end

function frontmatter(document::AbstractString)::AbstractDict
    header = split(document, "\n---\n"; limit = 2)[1]
    return PackageViews.parse_yaml_mapping(header[5:end], "generated document")
end

function generate_fixture(directory::AbstractString; body::AbstractString = BODY_PATH, front::AbstractString = FRONTMATTER_PATH, timestamp::DateTime = FIXED_TIME)::String
    fields = PackageViews.load_fields(FIELDS_PATH)
    records = PackageViews.load_inventory(directory, fields)
    return PackageViews.generate_document(records, fields, body, front, timestamp)
end
