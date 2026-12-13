# Contributing

## Set up

1. Install macOS 26, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
   (`brew install xcodegen`).
2. Run `Scripts/run.sh`. It builds a Debug copy and launches it as a child of your terminal, so
   it borrows the terminal's Screen Recording permission.
3. Builds are signed ad hoc. To sign with your own team instead, create `App/Local.xcconfig`
   (git ignores it):

   ```
   DEVELOPMENT_TEAM = ABCDE12345
   CODE_SIGN_IDENTITY = Apple Development
   ```

## Before you open a pull request

- `swift build` shows no warnings in the files you touched.
- `Scripts/test.sh` passes.
- `Scripts/build.sh` succeeds.
- For UI changes, attach `Scripts/snap.sh <state>` screenshots in both appearances
  (`APPEARANCE=light` and `APPEARANCE=dark`).
- For behavior changes, run `Scripts/verify.sh <journey>` and include each verdict.

Never attach a screenshot of your real screen. The demo states draw a synthetic desktop
(`DemoScene`) for this reason. Commit messages follow
[Conventional Commits](https://www.conventionalcommits.org).
