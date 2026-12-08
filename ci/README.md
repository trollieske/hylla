# CI

`github-workflows-test.yml` is the workflow this app is tested with: build on
Arch against the package recipe's dependencies, then `bin/test` offscreen on
every push.

It sits here rather than in `.github/workflows/` because the token that first
published this repository may not have the `workflow` scope. To turn it on:

```bash
mkdir -p .github/workflows
git mv ci/github-workflows-test.yml .github/workflows/test.yml
git commit -m "Run the tests on every push" && git push
```

A token with `gh auth refresh -s workflow` can do that directly.
