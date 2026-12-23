# JuliaPhylo website source

This directory contains the Quarto source for the JuliaPhylo website.  
This `readme` file contains notes for website maintainers.

## How to update the software issue templates

The GitHub issue template in
[add-update-software.yml](.github/ISSUE_TEMPLATE/add-update-software.yml)
helps software developers request that their package be listed or updated
in the task view.

If the list of tasks or subtasks in [taskview.fields.yaml](_websiteadmin/config/taskview.fields.yaml),
the list of keywords in [graphtype_keywords.csv](_websiteadmin/config/graphtype_keywords.csv),
or the set of CFF records in [packagedata/](./packagedata/) has changed, the issue template should be regenerated.
 On `main`, this happens automatically;
 `.github/workflows/update-software-issue-template.yml` regenerates
the template when those files change and opens a bot PR to `main`.
 Manual regeneration (for local testing or a branch) is done from the repository root:

```sh
julia --project=_websiteadmin/user-github-forms/ -e 'using Pkg; Pkg.instantiate()'
```

then

```sh
julia --project=_websiteadmin/user-github-forms/ _websiteadmin/user-github-forms/generate_issue_template.jl
```

The generator normalizes CRLF line endings and rewrites only the dynamic sections
(CFF source dropdown, task block, graph-type checkboxes); other sections are
preserved.
Direct manual edits to the generated template are not auto-corrected on
`main` (the template is excluded from the workflow trigger), so edits belong in the
vocabulary, keyword CSV, CFFs, or generator. Manual testing can use `workflow_dispatch`
with the `dry_run` option, which regenerates and reports the diff without creating a PR.

## How to render and publish the website

Some website content is updated with a julia script.
Then, the website is created using quarto + gihub pages.
See the quarto documentation on this
[here](https://quarto.org/docs/publishing/github-pages.html#publish-command).

To update + render the website locally, first install [quarto](https://quarto.org).
There are three steps to publish a new version of the website:

1. Update `task-view.qmd` by re-generating it, if package data has changed.
2. Commit and push the document.
3. Publish the website. 


### Edit the package records

Edit the package records in [packagedata/](./packagedata/),
then regenerate `task-view.qmd`
with the Julia project in `_websiteadmin/packageviews/`. Its field vocabulary,
body template, and front matter template are editable inputs.
Package data fields are documented in
[packagedata-notes.md](./_websiteadmin/packageviews/docs/packagedata-notes.md)
and formalized in
[taskview.fields.yaml](./_websiteadmin/config/taskview.fields.yaml).
Edit those inputs instead of the generated page.

Install Julia if needed, and then instantiate the committed environment once:

```sh
julia --project=_websiteadmin/packageviews/ -e 'using Pkg; Pkg.instantiate()'
```

Generate the page from the repository root:

```sh
julia --project=_websiteadmin/packageviews/ _websiteadmin/packageviews/src/generate_taskview.jl
```

Generation uses local files and makes no network requests.
The default log level is Info (`-vv`); use `-vvv` for Debug.
For identical bytes across runs, supply the same explicit local timestamp
with `--date-generated YYYY-MM-DDTHH:mm:ss`.
See [the template and vocabulary reference](_websiteadmin/packageviews/docs/taskview-template-schemes.md)
for path overrides, template syntax, field definitions, and publication counts.

### Render the site locally

Render the site locally to check that it's how you want it to be.
For this, run

```sh
quarto render
```

This will create (or update) a `_site/` folder
(which should *not* be committed on the main branch).
Check it out by opening `_site/index.html` and `_site/task-view.html` in a browser.

Commit the `task-view.qmd` created in step 1 once you are happy
(on the main branch).

### Publish

When ready to publish a new version of the website, make
sure you are on the main branch then run:
```sh
quarto publish gh-pages
```

<!--
## Verify generator changes

Instantiate the test environment once, then run the suite:

```sh
julia --project=_websiteadmin/packageviews/test/ -e 'using Pkg; Pkg.instantiate()'
julia --project=_websiteadmin/packageviews/test/ _websiteadmin/packageviews/test/runtests.jl
```

Check Julia formatting with the pinned Runic version:

```sh
julia --project=_websiteadmin/packageviews/test/ -m Runic --check \
  _websiteadmin/packageviews/src/ _websiteadmin/packageviews/test/
```
-->
