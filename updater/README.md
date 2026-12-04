# updater
Tool for automatically updating downloads page through source files.

Do not directly edit any files in the `outputs`, `profile`, or `gitlab` directory, as these files are updated by *automatic actions*, from *template*, when *source files* or *translations* are changed.

## source files
Update source files with newest information.
- [`links.yml`](./links.yml)
- [`releases.yml`](./releases.yml)

## templates
Templates in the [templates](./templates) directory can be altered, and will affect all languages.
- [`README.md.tmpl`](./templates/README.md.tmpl) - main downloads page for our GitHub profile (`profile/`) and for [gitlab.com/getlantern/lantern](https://gitlab.com/getlantern/lantern) (`gitlab/`)
- [`footer.html.tmpl`](./templates/footer.html.tmpl) - social media links for helpdesk footer

## translations
For every translation file in the [translations](./translations) directory, a new file will be made.
- [`common.json`](./translations/common.json) has permanent links and endonyms common to all translations

## outputs
For outputs to be used in other contexts, like helpdesk footers.

## automatic actions
Any file changed in this directory will trigger an update of all translations using the _source files_, _templates_, and _translations_ cited above.
- [update.yml](../.github/workflows/update.yml)

On `main`, the action also pushes `gitlab/README*.md` and `resources/` to [gitlab.com/getlantern/lantern](https://gitlab.com/getlantern/lantern) with [push-gitlab.sh](../.github/scripts/push-gitlab.sh), using the `GITLAB_TOKEN` secret.
