# Releasing

1. Update the changelog and verify the bundled version, hashes, licences and
   `NOTICE`. Check the Apache ECharts release notes and wait at least two weeks
   after upstream publication before adopting an update.
2. Run `swift test`, `swift test -c release` and `Scripts/build-docc.sh`.
3. Ensure CI passes on the release commit and the README requirements and
   supported-platform claims match the evidence.
4. Set the version and release date in `CITATION.cff` and the `from:` version
   in the README and `GettingStarted.md`.
5. Commit the release changes, create an annotated version tag on that commit,
   and publish release notes with the user-visible changes and the ECharts
   version. The Swift Package Index rebuilds the documentation for the new tag.

To update ECharts, run `Scripts/update-upstream.sh <exact-version>`, review the
diff including `Licenses/`, update `EChartsRenderer.echartsVersion`, and bump
`ArtworkKey.currentRevision` if output can change. `--notices` regenerates only
the licence files. Keep `WebRenderHost.swift` identical to the shared host
described in [the engine package contract](Documentation/ENGINE-PACKAGE-CONTRACT.md).
