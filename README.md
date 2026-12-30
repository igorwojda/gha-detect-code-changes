# gha-detect-code-changes

GitHub Action that detects whether a push or pull request changes code or only docs.

## Usage

Outputs `code=false` when a push or pull request changes only docs, so later jobs can skip build and tests. Skip jobs with `if:` instead of `paths-ignore`: a skipped job passes a required check, a workflow that never ran leaves the PR waiting.

```yaml
jobs:
  changes:
    name: Detect code changes
    runs-on: ubuntu-24.04
    outputs:
      code: ${{ steps.diff.outputs.code }}
    steps:
      - id: diff
        uses: igorwojda/gha-detect-code-changes@v1
        # with:
        #   docs-patterns: |
        #     *.md docs/*
        #   code-patterns: |
        #     *.kt *.swift

  build:
    needs: changes
    if: ${{ !cancelled() && needs.changes.outputs.code != 'false' }}
```

| Input | Default | |
|---|---|---|
| `docs-patterns` | Text docs (`*.md`, `*.rst`, `*.adoc`, `*.txt`, `*.pdf`, ...), `docs/*`, `assets/*`, `.claude/*`, store metadata in `fastlane/metadata/*`, GitHub issue templates, `LICENSE*`, `CHANGELOG*`, `CODEOWNERS`. See [action.yml](action.yml). | Shell globs separated by spaces or newlines. `*` also matches `/`, case is ignored. |
| `code-patterns` | Source files of JVM/Android, Apple, Flutter, web/JS/TS, Python, Go, Rust, Ruby, PHP, .NET, Elixir, SQL, shell, Terraform, plus `requirements*.txt` and `CMakeLists.txt`. | Same format. Wins over `docs-patterns`, so `docs/conf.py` counts as code. |
| `token` | `github.token` | Needs `contents: read` and `pull-requests: read`. |

Files matching neither list count as code. A renamed file counts under both its old and its new name. Assumes code changed when the file list is unknown: manual run, new branch, or a change that reaches the GitHub API limit (300 files in a push, 3000 in a pull request).

## Versioning

Every merge to `main` publishes a patch release (`v1.0.1`, `v1.0.2`, ...) and moves the major tag `v1` to it. Pin `@v1` for updates, or a full version to freeze. For a new major or minor, push a tag like `v2.0.0` by hand; the next merge bumps from it.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).