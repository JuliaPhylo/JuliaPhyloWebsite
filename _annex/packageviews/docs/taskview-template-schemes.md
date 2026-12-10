# Task view generation

The Julia project in `_annex/packageviews/` generates `task-view.qmd` directly.
Documenter.jl is not involved; Quarto renders the resulting document.

## Command and inputs

From the repository root:

```sh
julia --project=_annex/packageviews/ _annex/packageviews/src/generate_taskview.jl [options]
```

| Option | Default |
| --- | --- |
| `--output` | `task-view.qmd` |
| `--data-source` | `packagedata/` |
| `--fields-config` | `_annex/packageviews/config/taskview.fields.yaml` |
| `--body-template` | `_annex/packageviews/templates/_task-view.qmd` |
| `--frontmatter-template` | `_annex/packageviews/templates/_task-view.frontmatter.yaml` |
| `--date-generated` | Current local time, to the second |
| `-v`, `-vv`, `-vvv` | `-vv`, Info logging |
| `--quiet` | Disabled; enables error-only logging |
| `--check` | Disabled; compares without writing |
| `--help` | Prints command help |

Default paths resolve relative to the repository containing the script.
Explicit relative path overrides resolve relative to the caller's working directory.
The output directory must already exist.
Logs go to stderr: `-v` selects Warn, `-vv` Info, and `-vvv` or more Debug.
`--quiet` and `-v` cannot be combined.

The generator validates inputs, prepares ordered view data, renders the body,
counts published records, renders front matter, and replaces the output with a
completed temporary file in the same directory.
Errors leave the previous output intact.
An output path that points at an inventory record, the vocabulary, or either template is rejected.

## Ordered vocabulary

`config/taskview.fields.yaml` contains one `fields` sequence.
Entries without `task-view-heading` describe ordinary record fields.
Entries with `task-view-heading` define the task hierarchy:

```yaml
fields:
  - field: title
    description: Full software name.
  - field: phylogenies
    description: Working with phylogenetic trees and networks.
    task-view-heading: Phylogenies
    children:
      - field: read-phylogenies
        description: Reading phylogenetic trees and networks.
        task-view-heading: Reading phylogenies
        aliases: [reading-trees]
```

Sequence position determines order at each level.
Hierarchy determines heading depth, starting at level two.
Canonical anchors come directly from the `field` key:
`read-phylogenies` becomes `{#read-phylogenies}`.
No separate anchor, order, or parent property is needed.
Field keys must be lowercase kebab-case and globally unique.
Optional `aliases` preserve unambiguous legacy anchors and cannot collide with
canonical anchors or other aliases.
Keep static template heading IDs distinct from the vocabulary as well.

The supplied hierarchy follows the inventory's task assignments.
It does not recreate distinctions that existed only in the old hand-edited page,
such as its separate ancestral-state section or combined gene-tree/species-delimitation
section. Those require new curated assignments if wanted.
Configured empty leaf sections remain visible; placeholder wording belongs to the template.

## Inventory contract

The generator reads immediate `*.yaml` and `*.yml` files in the data directory.
Each file describes one package or JLL. Its filename stem is its stable identifier,
using letters, digits, underscores, dots, and hyphens.
Duplicate identifiers or titles, compared without case, and duplicate real UUIDs fail.
The `notregistered` sentinel may appear in multiple records.

Records are sorted by lowercase title, then original title, then identifier.
This order applies within task sections, the review list, and the alphabetical index.
Task assignments follow the vocabulary hierarchy:

```yaml
task:
  - phylogenies:
      - read-phylogenies: "Reads Newick trees."
  - interact-with-external-resources: "Calls an external program."
```

Parent tasks contain child mappings; leaf tasks contain text or null.
Unknown tasks, wrong parents, and duplicate assignments fail.
Record fields must be described in the vocabulary.
Adding an ordinary metadata field does not make it a display heading.

Null, empty, or absent `message` values mean missing descriptions.
Null, empty, or absent `task` values mean no assignments.
Null versions and release dates remain unknown.
The `0000-00-00` sentinel is retained for unreleased or uncurated records.
Quoted and unquoted YAML dates are kept as strings and checked as calendar dates
without deriving activity thresholds.
Malformed required fields, duplicate YAML mapping keys, and multiple YAML documents fail.

The review list distinguishes missing package descriptions, missing task descriptions,
no task assignments, and records not yet human-curated.
Uncurated records can have valid assignments and still appear under those tasks.
Every valid inventory record appears in the default alphabetical index.

`date-updated` describes the recorded codebase update, `date-curated` describes
human review of the YAML record, and `date-generated` describes this document.
The generator reports supplied dates. It does not fetch GitHub data or infer
“No updates in past year” badges from today's date.
Known code update dates appear in the alphabetical index.

## Templates and delimiters

The single body template is `templates/_task-view.qmd`.
The user front matter is `templates/_task-view.frontmatter.yaml`: a YAML mapping
without surrounding `---` fences.
Both use [OteraEngine.jl](https://mommawatasu.github.io/OteraEngine.jl/stable/tutorial/)
with exactly these delimiters:

```text
expression_block_start = "{{{"
expression_block_end   = "}}}"
control_block_start    = "{{%"
control_block_end      = "%}}"
comment_block_start    = "{{#"
comment_block_end      = "#}}"
```

The extra wrapping separates template syntax from Quarto shortcodes such as
`{{< ... >}}` and heading attributes such as `{#anchor}`.
Otera uses Julia expressions and control syntax inside Jinja-style blocks:

```text
{{# This comment does not reach the output. #}}
{{% for entry in packages %}}
- {{{ entry.link }}} — {{{ entry.description }}}
{{% end %}}
```

If literal LaTeX composition contains adjacent braces such as `{{`, `{{{`,
`}}`, or `}}}`, separate the braces with spaces where needed:
`{ {`, `{ { {`, `} }`, or `} } }`, preserving the intended TeX meaning.
Do not split intentional Quarto shortcodes.
Otera 1.1.3 recognizes overlapping delimiters in runs of four braces.
Use `section.anchor` for a generated heading attribute instead of putting an
expression directly beside a literal closing brace.

HTML autoescaping is disabled because the output is Markdown.
Prepared prose escapes Markdown and HTML metacharacters and collapses internal whitespace.
Link destinations encode delimiter characters.
Source descriptions are treated as plain prose.
When accessing raw `entry.record.metadata`, escape values for their Markdown, HTML,
or YAML context. Front matter interpolation may need YAML quoting or a block scalar.

Whitespace settings are `autospace=false`, `lstrip_blocks=false`, `trim_blocks=true`.
A newline immediately after a control block is normally removed.
An inline control block ending a list item uses `{{% end +%}}` to preserve that newline.
Output uses LF line endings and exactly one final newline; internal template
whitespace is otherwise preserved.

Templates are trusted project source and can evaluate Julia expressions.
Keep them free of network access, clocks, randomness, and filesystem-dependent ordering.
The supplied templates do not use those operations.

## Template context

| Name | Contents |
| --- | --- |
| `packages` | All prepared entries, alphabetically ordered |
| `sections` | Task sections in vocabulary order, flattened depth first |
| `review` | Entries with one or more review reasons |
| `fields` | Parsed vocabulary, including metadata definitions |
| `inventory_count` | Number of validated inventory records |
| `date_generated` | Formatted local generation timestamp |
| `package_listing` | Final count mapping; available only in the front matter template, after body rendering |

Sections expose `field`, `heading`, `heading_prefix`, `anchor`, `alias_anchors`,
`description`, `entries`, and `is_leaf`.
`heading` and `description` are Markdown-safe prose.
`anchor` is a complete `{#field-name}` attribute; `alias_anchors` are complete empty spans.

Entries expose `record`, `link`, `marker`, `description`, `badges`, `activity`,
`review_reasons`, and `review_summary` (the reasons joined into a sentence).
The description is task-specific within a task section and general elsewhere.
Missing descriptions become empty strings so the template controls placeholder wording.

The normalized record exposes `id`, `title`, `kind`, `description`, `url`, `version`,
`date_released`, `date_updated`, `date_curated`, `registered`, `uuid`, `tasks`,
`source_url`, and `metadata`. Optional values use Julia `nothing`.
`metadata` retains the original mapping, including authors, abstract, and graph types.
Task assignments expose `field` and `description`.

### Publication counts

Use `entry.link` whenever a package is published.
It contains a temporary `<!-- packageviews:IDENTIFIER -->` marker and the Markdown link.
The generator counts distinct markers in the rendered body and removes them before
writing the document. Repeated appearances count once; omitted records count as unpublished.
The default alphabetical index publishes every record.
This means publication in the generated document, not deployment of the website.

For a custom link layout, emit `entry.marker` beside the visible entry instead.
Do not emit markers for undisplayed packages, in examples, or in hidden comments.
Hard-coded links without markers do not contribute to the count.
Unknown marked identifiers fail.
Final counts are available to the front matter template after the body has rendered.

## Generated front matter

User metadata retains template order and is serialized after rendering.
Original comments and quoting are not preserved in that serialization.
The generator owns `date-generated` and the entire `package-listing` mapping:
template values under those reserved keys are replaced.
There is no timestamp history.

For the current inventory:

```yaml
date-generated: "2026-12-09T12:00:00" # illustrative local timestamp
package-listing:
  number-of-packages: 127
  number-of-packages-in-inventory: 127
  number-of-unique-packages-published: 127
  number-of-packages-not-published: 0
  by-type:
    package: 110
    jll: 17
  by-task-assignment:
    assigned: 108
    unassigned: 19
  by-description:
    present: 118
    missing: 9
```

`number-of-packages` remains an alias of the explicit inventory count.
Unpublished is inventory minus unique published records.
All `by-*` breakdowns describe the full inventory, independent of template filtering.
Assigned means at least one leaf task assignment, even with a missing description.
Description presence means a nonempty general `message`.

## Reproducibility and checks

The committed `Project.toml` and `Manifest.toml` lock generation dependencies;
the manifest records Julia 1.13.4. Use that version for byte-for-byte reproduction.
Dependency installation through `Pkg.instantiate()` is a separate setup step that
may use the network. Generation never instantiates, resolves, or updates dependencies.
The separate test environment pins Test and Runic.

Default runs use the executing machine's local time and change the timestamp.
For identical bytes, supply the same `--date-generated YYYY-MM-DDTHH:mm:ss` value
and keep data, vocabulary, templates, Julia, and the manifest unchanged.
Record that timestamp input alongside the revision when preserving a reproducible build.
No timezone offset is attached because the field intentionally records local wall time.

`--check` returns zero when the output matches, ignoring only the top-level
`date-generated` line; otherwise it returns one without writing.
A timestamp displayed in a custom body template remains part of that comparison:
use a fixed timestamp in that case.

Tests cover input normalization and failures, ordering and anchors, exact delimiters,
publication filtering and deduplication, metadata merging, determinism, safe writes,
and CLI execution from another directory.
See the repository README for test, formatting, and Quarto preview commands.
