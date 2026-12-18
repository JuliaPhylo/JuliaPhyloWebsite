@testset "YAML boundaries and ordered vocabulary" begin
    @test_throws Exception PackageViews.parse_yaml_mapping("title: A\ntitle: B\n", "duplicate")
    @test_throws ArgumentError PackageViews.parse_yaml_mapping("---\na: 1\n---\nb: 2\n", "multiple")
    @test_throws ArgumentError PackageViews.parse_yaml_mapping("- a\n", "sequence")
    @test PackageViews.parse_yaml_mapping("date: 0000-00-00\n", "date")["date"] == "0000-00-00"
    fields = PackageViews.load_fields(FIELDS_PATH)
    # Filter for parent tasks (those with children), excluding graphtype which has heading but no children
    parent_tasks = filter(field -> field.heading !== nothing && !isempty(field.children), fields)
    @test first(parent_tasks).field == "phylogenies"
    @test first(first(parent_tasks).children).field == "read-phylogenies"
    @test last(parent_tasks).field == "phylogenetics-in-specific-fields"
    mktempdir() do directory
        config = joinpath(directory, "fields.yaml")
        for invalid in [
                "fields:\n  read-phylogenies: Reading\n",
                "fields:\n  - field: Bad_Name\n    description: bad\n",
                "fields:\n  - field: title\n    description: first\n  - field: title\n    description: second\n",
                "fields:\n  - field: first\n    description: first\n    task-view-heading: First\n    aliases: [first]\n",
            ]
            write(config, invalid)
            @test_throws ArgumentError PackageViews.load_fields(config)
        end
    end
end

@testset "Inventory normalization and validation" begin
    with_inventory() do directory
        fields = PackageViews.load_fields(FIELDS_PATH)
        records = PackageViews.load_inventory(directory, fields)
        @test getproperty.(records, :title) == ["Alpha.jl", "beta_jll.jl", "Gamma.jl"]
        @test getproperty.(first(records).tasks, :field) == ["read-phylogenies", "interact-with-external-resources"]
        @test last(records).version === nothing
        @test last(records).date_released === nothing
        @test last(records).description === nothing
        @test PackageViews.review_reasons(records[2]) == ["Missing task description", "Not yet human-curated"]
        @test PackageViews.review_reasons(records[3]) == ["Missing package description", "No task assignments"]
        path = joinpath(directory, "Alpha.yaml")
        original = read(path, String)
        for (key, invalid) in [
                ("type", "unknown"),
                ("registered", "true"),
                ("uuid", "not-a-uuid"),
                ("url", "javascript:alert(1)"),
                ("date-updated", "2026-02-30"),
                ("version", true),
                ("task", [Dict("typo" => "Unknown task")]),
                ("task", [Dict("phylogenies" => [Dict("read-alignments" => "Wrong parent")])]),
                (
                    "task", [
                        Dict(
                            "phylogenies" => [
                                Dict("read-phylogenies" => "one"), Dict("read-phylogenies" => "two"),
                            ]
                        ),
                    ],
                ),
            ]
            record = PackageViews.parse_yaml_mapping(original, path)
            record[key] = invalid
            YAML.write_file(path, record)
            @test_throws ArgumentError PackageViews.load_inventory(directory, fields)
        end
        write(path, original)
        cp(path, joinpath(directory, "duplicate.yaml"))
        @test_throws ArgumentError PackageViews.load_inventory(directory, fields)
        rm(joinpath(directory, "duplicate.yaml"))
        record = PackageViews.parse_yaml_mapping(original, path)
        record["registered"] = false
        record["uuid"] = "notregistered"
        record["message"] = " "
        record["task"] = nothing
        YAML.write_file(path, record)
        normalized = first(PackageViews.load_inventory(directory, fields))
        @test normalized.description === nothing
        @test isempty(normalized.tasks)
    end
end
