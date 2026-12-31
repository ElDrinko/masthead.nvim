# Contributing

Turn on the git hooks once after cloning:

```sh
git config core.hooksPath .githooks
```

- Nothing is pushed to `main`. Every change gets there through a pull request, which is squashed into one commit.
- Commits and pull request titles are [Conventional Commits](https://www.conventionalcommits.org), such as `feat(bars): show the branch`. The title becomes the commit on `main`.
- CI must pass before a pull request is merged. Run the same tests on your computer with `nvim --clean -l test.lua`.
