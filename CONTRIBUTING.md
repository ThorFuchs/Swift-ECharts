# Contributing

Thanks for helping improve Swift-ECharts. Open an issue for a reproducible bug
or a focused proposal before starting larger work, then submit a pull request
against `main`.

## Set up

Use macOS with Xcode 27.2 or newer (Swift 6.4). The only Swift dependency is
[Swift-JSON](https://github.com/ThorFuchs/Swift-JSON); the tests need JavaScriptCore and a working WebKit content
process.

```sh
swift build
swift test                       # debug
swift test -c release            # release
Scripts/build-docc.sh            # DocC, symbol documentation and guide examples
SWIFT_ECHARTS_BENCHMARK=1 swift test -c release --filter RenderBenchmark
```

CI runs these steps, the iOS Simulator tests and a visionOS build, and a Linux
job that checks the scripts with `shellcheck` and the page scripts and
manifests; see the [workflow](.github/workflows/ci.yml).

## Make a change

- Keep changes focused, and add a regression test for every behavioral fix.
- Document every public symbol with a DocC comment; `Scripts/build-docc.sh`
  fails on undocumented public API and on DocC warnings.
- Add an entry under the unreleased version in [CHANGELOG.md](CHANGELOG.md),
  and call out anything that breaks source compatibility.
- Follow the [engine package contract](Documentation/ENGINE-PACKAGE-CONTRACT.md)
  shared with Swift-Mermaid and Swift-KaTeX. `WebRenderHost.swift` is the
  shared host: change it in every package together and update the checksum.
- Keep rendering deterministic, and keep input JSON-only: never accept
  JavaScript functions or external resources.
- Keep shell scripts `shellcheck`-clean and files in the style of
  [`.editorconfig`](.editorconfig).
- Don't hand-edit the vendored ECharts bundle or the licence files; use
  `Scripts/update-upstream.sh` as described in [RELEASING.md](RELEASING.md).

## Licensing and conduct

Contributions are licensed under the [Apache License 2.0](LICENSE), section 5.
Follow the [Code of Conduct](CODE_OF_CONDUCT.md), and report vulnerabilities
privately as described in [SECURITY.md](SECURITY.md).
