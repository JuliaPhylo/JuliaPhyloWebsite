@testset "Template delimiters, whitespace, and escaping" begin
    mktempdir() do directory
        path = joinpath(directory, "test.qmd")
        write(
            path, """{{# ignored comment #}}
            {{% for name in names %}}
            {{{ name }}}
            {{% end %}}
            {{< quarto-shortcode >}}
            ## Header {#header}
            LaTeX: { { { x } } }
            """
        )
        rendered = PackageViews.render_template(path, Dict(:names => ["A", "B"]))
        @test rendered == "A\nB\n{{< quarto-shortcode >}}\n## Header {#header}\nLaTeX: { { { x } } }\n"
        write(path, "{{{ absent }}}")
        @test_throws ArgumentError PackageViews.render_template(path, Dict{Symbol, String}())
    end
    @test PackageViews.markdown_text("A [label] <tag> & (trees)") == "A \\[label\\] &lt;tag&gt; &amp; (trees)"
    @test PackageViews.markdown_text("one\n two") == "one two"
    @test PackageViews.markdown_url("https://example.org/a(b)<c>") == "https://example.org/a(b)%3Cc%3E"
end

@testset "Generation and publication accounting" begin
    with_inventory() do directory
        document = generate_fixture(directory)
        metadata = frontmatter(document)
        listing = metadata["package-listing"]
        @test metadata["date-generated"] == "2026-12-09T12:34:56"
        @test listing["number-of-packages"] == 3
        @test listing["number-of-packages-in-inventory"] == 3
        @test listing["number-of-unique-packages-published"] == 3
        @test listing["number-of-packages-not-published"] == 0
        @test listing["by-type"] == Dict("package" => 2, "jll" => 1)
        @test listing["by-task-assignment"] == Dict("assigned" => 2, "unassigned" => 1)
        @test listing["by-description"] == Dict("present" => 2, "missing" => 1)
        @test !occursin("<!-- packageviews:", document)
        @test !occursin("{{{", document)
        @test !occursin("No updates in past year", document)
        @test occursin("Recorded code update: 2020-01-02.", document)
        @test occursin("[]{#reading-trees}", document)
        @test occursin("### Reading phylogenies {#read-phylogenies}", document)
        @test occursin("No packages currently listed.", document)
        @test occursin("No package description recorded.", document)
        @test document == generate_fixture(directory)
        later = generate_fixture(directory; timestamp = DateTime(2030, 1, 1))
        @test later != document
        @test PackageViews.without_generation_date(later) == PackageViews.without_generation_date(document)
        @test PackageViews.without_generation_date(document * "\n") != PackageViews.without_generation_date(document)
        custom = joinpath(directory, "custom.qmd")
        write(custom, "{{{ packages[1].link }}}\n{{{ packages[1].link }}}\n")
        filtered = frontmatter(generate_fixture(directory; body = custom))["package-listing"]
        @test filtered["number-of-unique-packages-published"] == 1
        @test filtered["number-of-packages-not-published"] == 2
        write(custom, "No package entries.\n")
        @test frontmatter(generate_fixture(directory; body = custom))["package-listing"]["number-of-packages-not-published"] == 3
        write(custom, "<!-- packageviews:Unknown -->")
        @test_throws ArgumentError generate_fixture(directory; body = custom)
        mkdir(joinpath(directory, "templates"))
        front = joinpath(directory, "templates", "front.yaml")
        write(
            front, """
            title: "Inventory: {{{ inventory_count }}}"
            custom:
              keep: true
            date-generated: ignored
            package-listing: ignored
            published: {{{ package_listing["number-of-unique-packages-published"] }}}
            """
        )
        updated = frontmatter(generate_fixture(directory; front = front))
        @test updated["title"] == "Inventory: 3"
        @test updated["custom"]["keep"] === true
        @test updated["published"] == 3
        @test updated["date-generated"] == "2026-12-09T12:34:56"
        for invalid in ["---\ntitle: fenced\n", "title: [invalid", "- sequence\n"]
            write(front, invalid)
            @test_throws Exception generate_fixture(directory; front = front)
        end
    end
end

@testset "Current inventory and vocabulary coverage" begin
    fields = PackageViews.load_fields(FIELDS_PATH)
    records = PackageViews.load_inventory(joinpath(REPOSITORY, "packagedata"), fields)
    document = PackageViews.generate_document(records, fields, BODY_PATH, FRONTMATTER_PATH, FIXED_TIME)
    @test frontmatter(document)["package-listing"]["number-of-unique-packages-published"] == length(records)
    @test frontmatter(document)["package-listing"]["number-of-packages-not-published"] == 0
    for field in PackageViews.all_fields(fields)
        field.heading === nothing && continue
        @test occursin("{#$(field.field)}", document)
    end
    index = split(split(document, "### Julia packages {#package-index}\n")[2], "### Other resources")[1]
    @test count(line -> startswith(line, "- ["), split(index, '\n')) == length(records)
    @test all(record -> occursin("](<$(PackageViews.markdown_url(record.url))>)", index), records)
end
