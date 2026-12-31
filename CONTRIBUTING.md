# Contributing

Thanks for being here! masthead.nvim gets better with every person who uses it, and you don't have to be a Lua expert to help. A clear bug report, a fixed typo or a screenshot of a header that looks odd in your colorscheme are all real contributions.

## Issues and ideas

Found something strange, or have an idea? Please [open an issue](https://github.com/ElDrinko/masthead.nvim/issues/new/choose). No question is too small, and half an idea is a fine start.

## Good first contributions

- **Teach "Inside" your language.** It finds functions, types and headings by their treesitter names, in `M.inside` in `lua/masthead/facts.lua`. If your language shows too little there, it is often a one-line change.
- **Show your project's language.** The top edge reads files such as `go.mod` and `Cargo.toml`, in `package` in the same file. Yours may be missing.
- **Share a header field.** If you wrote one that others could use, open an issue with it.
- **Improve the README** wherever it left you guessing.

Small fixes don't need an issue first. For something bigger, let's talk before you put your evening into it.

## Your first pull request

1. Fork and clone the repository, and turn on the git hooks once. They tell you early what CI would say later:

   ```sh
   git config core.hooksPath .githooks
   ```

2. Make your change on a branch. To try it, start Neovim in the repository with only this plugin:

   ```sh
   nvim --clean --cmd "set rtp^=." -c "lua require('masthead').setup()" README.md
   ```

3. Run the tests. Please add one if you change how something behaves; `test.lua` has plenty to copy from.

   ```sh
   nvim --clean -l test.lua
   ```

4. Open the pull request. A draft is welcome if you're stuck or want an early opinion.

Commits and pull request titles are [Conventional Commits](https://www.conventionalcommits.org), such as `feat: show the branch` or `fix: keep the focus`. Never used them? Don't worry, we can fix the title together. Your pull request becomes one commit on `main` once CI passes.

## Releasing

Raise the version in `VERSION` in a pull request. Once that is merged and the test passes, GitHub publishes the release with everything that changed. It's `fix` for the last number, `feat` for the middle one. Before 1.0.0, a change that breaks somebody's config raises the middle one too.
