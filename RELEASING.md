# Releasing

1. Update the changelog and verify the bundled version, hashes, licences and
   `NOTICE`. Check the Apache ECharts release notes and wait at least two weeks
   after upstream publication before adopting an update.
2. Run `swift test`, `swift test -c release` and `Scripts/build-docc.sh`.
3. Ensure CI passes on the release commit and the README requirements and
   supported-platform claims match the evidence.
4. Set the version and release date in `CITATION.cff` and the `from:` version
   in the README and `GettingStarted.md`.
5. Open a pull request with the release changes that also sets `VERSION` to
   the new version, and merge it once CI passes. On the push to `main`,
   `.github/workflows/release.yml` creates the version tag on the merge commit
   and a GitHub release with generated notes. Edit the release notes to give
   the user-visible changes and the ECharts version.
   The Swift Package Index rebuilds the documentation for the new tag.

To update ECharts, run `Scripts/update-upstream.sh <exact-version>`, review the
diff including `Licenses/`, update `EChartsRenderer.echartsVersion`, and bump
`ArtworkKey.currentRevision` if output can change. `--notices` regenerates only
the licence files.
