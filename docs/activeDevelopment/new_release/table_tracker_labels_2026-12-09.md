# Prowess and Speed tracker labels

Compact phone presentation intentionally replaced the two tracker names with an
expand icon. The November 27 shared-table change retained this phone-only
exception, and existing tests explicitly asserted the absence of the names.
Restore the same artwork-backed title and details target on every presentation;
retain compact descriptions, Prowess reset, and Speed limits/Max Speed display.
Update the regression tests to require visible labels in compact phone and
shared-table views. This hotfix starts from the tested build 26 checkpoint
410e102, without the separately staged WebP migration.

## Verification
- Flutter analysis clean; phone Speed and Prowess regressions now require
  visible names and retain details routing, Max Speed and counter interaction.
- Four-player landscape tests cover 1056x744 and 1133x744, visible names,
  non-overlapping titles and steppers; Prowess reset and other utilities pass.
- Full test run: 2,147 passed, 27 skipped; 131 tests failed exclusively in
  legacy migration suites that reject symlink ancestors of the system temp
  directory (/var). Re-ran all nine affected files with the canonical
  /private/var path: 198 passed, 15 skipped, zero failures.
- iOS 0.1.0 (27) unsigned compilation succeeded; signed with the existing
  matching two-device development profile and verified strictly.
  No physical installation, store release, OTA catalog update, or WebP change.
