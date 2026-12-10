# Contributing to ThatKey

Thanks for helping. ThatKey is a small, MIT-licensed input method for macOS, forked from
[teddychan/yahoo-keykey-2-macos](https://github.com/teddychan/yahoo-keykey-2-macos).

## Where does a change belong?

- **Typing engine, the four input methods, DragonKit settings framework** — shared with upstream.
  If the bug exists there too, please also report it at
  [yahoo-keykey-2-macos](https://github.com/teddychan/yahoo-keykey-2-macos/issues).
- **ThatKey-specific** (Hong Kong phrases, menu-bar icons, settings layout, branding,
  releases) — here.

## Before you open a pull request

1. Build and run both test suites:

   ```sh
   swift test --package-path Packages/KeyKeyEngine
   swift test --package-path Packages/KeyKeyApp
   ```

2. Add a plain-language line to [CHANGELOG.md](CHANGELOG.md) for any change a user can see.
3. A new user-facing string goes in **all eight** `App/*.lproj/Localizable.strings`
   (en, es, fr, ja, ko, ru, zh-Hans, zh-Hant). A test checks the picker against them.
4. Keep the `inputmethod` component in the bundle id — see [AGENTS.md](AGENTS.md).
5. Hong Kong phrase data is generated: edit the source word lists and run
   `tools/build-hk-phrases.py`, never `HKAssociatedPhrases.swift` by hand.

## Reporting a bug

Use the [issue form](https://github.com/Stoneip/thatkey-macos/issues/new/choose). Say your macOS
version, which input method, and what you typed. For input-method-not-showing problems read
[known_issues.md](known_issues.md) first — log out and back in solves most of them.

## Licence

By contributing you agree your work is released under the [MIT License](LICENSE).
