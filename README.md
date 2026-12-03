# github-actions

Reusable GitHub Actions and workflows shared across my repositories.

## Actions

### [detect-code-changes](detect-code-changes)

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
        uses: igorwojda/github-actions/detect-code-changes@v1
        # with:
        #   docs-patterns: |
        #     *.md
        #     docs/*

  build:
    needs: changes
    if: ${{ !cancelled() && needs.changes.outputs.code != 'false' }}
```

| Input | Default | |
|---|---|---|
| `docs-patterns` | `*.md`, `docs/*`, `.claude/*`, `assets/*`, `LICENSE` | Newline-separated shell globs (`*` also matches `/`). |
| `token` | `github.token` | Needs `contents: read` and `pull-requests: read`. |

Assumes code changed when the file list is unknown: manual run, new branch, or a push over 300 files.

## License

MIT, see [LICENSE](LICENSE).