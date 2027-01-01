# Upcoming changes

[Release history](../CHANGELOG.md)

Each English Markdown file here describes one user-visible change. Name it `<component>.<short-name>.md`. Use `hub` for the launcher, `site` for the website or an app ID from the catalog. Use one bullet per change. Explain the effect on the user and include a shortcut or action when useful. Leave out internal report IDs and private details.

Preview all pending changes with `python3 scripts/changeset.py`. Preview one component with `python3 scripts/changeset.py hub` or `python3 scripts/changeset.py voice`. The command reads local files only.

When preparing a release, review the selected notes against its actual changes. Use the reviewed bullets for the English GitHub release description. After release, add the tagged section to CHANGELOG.md and remove only the included files in the same commit. Keep in-app translations separate. Website changes do not ship with the launcher.
