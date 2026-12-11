# JuliaPhylo website source

This directory contains the Quarto source for the JuliaPhylo website.  
This `readme` file contains notes for website maintainers.

## How to render and publish the website

Some website content is updated with a julia script.
Then, the website is created using quarto + gihub pages.
See the quarto documentation on this
[here](https://quarto.org/docs/publishing/github-pages.html#publish-command).

To update + render the website locally, first install [quarto](https://quarto.org).
There are three steps to publish a new version of the website:

1. Create or update `task-view.qmd` by generating it.
2. Commit and push the document.
3. Publish the website. 


1. Edit the package records in [packagedata/](./packagedata/),
   then regenerate `task-view.qmd`
   with the Julia project in `_annex/packageviews/`. Its field vocabulary,
   body template, and front matter template are editable inputs.
   Package data fields are documented in
   [packagedata-notes.md](./_annex/packageviews/docs/packagedata-notes.md)
   and formalized in
   [taskview.fields.yaml](./_annex/packageviews/config/taskview.fields.yaml).
   Edit those inputs instead of the generated page.

   Install Julia 1.13.4 and instantiate the committed environment once:

   ```sh
   julia --project=_annex/packageviews/ -e 'using Pkg; Pkg.instantiate()'
   ```

   Generate the page from the repository root:

   ```sh
   julia --project=_annex/packageviews/ _annex/packageviews/src/generate_taskview.jl
   ```

   Generation uses local files and makes no network requests.
   The default log level is Info (`-vv`); use `-vvv` for Debug.
   For identical bytes across runs, supply the same explicit local timestamp
   with `--date-generated YYYY-MM-DDTHH:mm:ss`.
   See [the template and vocabulary reference](_annex/packageviews/docs/taskview-template-schemes.md)
   for path overrides, template syntax, field definitions, and publication counts.

2. Render the site locally to check that it's how you want it to be.
   For this, run

   ```sh
   quarto render
   ```

   This will create (or update) a `_site/` folder
   (which should *not* be committed on the main branch).
   Check it out by opening `_site/index.html` and `_site/task-view.html` in a browser.

   Commit the `task-view.qmd` created in step 1 once you are happy
   (on the main branch).

3. When ready to publish a new version of the website, make
   sure you are on the main branch then run:
   ```sh
   quarto publish gh-pages
   ```

## Verify generator changes

Instantiate the test environment once, then run the suite:

```sh
julia --project=_annex/packageviews/test/ -e 'using Pkg; Pkg.instantiate()'
julia --project=_annex/packageviews/test/ _annex/packageviews/test/runtests.jl
```

Check Julia formatting with the pinned Runic version:

```sh
julia --project=_annex/packageviews/test/ -m Runic --check \
  _annex/packageviews/src/ _annex/packageviews/test/
```
