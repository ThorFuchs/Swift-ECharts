# Example catalogue

The official examples of Swift-ECharts: one folder per chart type and
a manifest that describes them. Every type has three tiered examples, and most
add variations: 161 charts of 26 types. They are original,
written for this package, and licensed like the rest of the repository
(Apache-2.0).

The gallery app of
[Swift-Diagram-Engine](https://github.com/ThorFuchs/Swift-Diagram-Engine)
(`Apps/DiagramGallery`) copies this folder, so this catalogue is the single
source of truth for the gallery's ECharts section. It never fetches examples at
runtime.

## Tiers and variations

Every type starts with exactly one example per tier, in this order:

| Tier | What it shows |
| --- | --- |
| `simple` | The smallest chart that shows what the type is for, in the default styling. A starting point to copy. |
| `advanced` | A realistic, medium-sized chart that uses the type's important options: several series, labels, legends, scales, mark lines. |
| `showcase` | A polished chart with custom styling: the shared palette, gradients, rich-text labels, visual maps, careful layout. |

After the tiers a type can list any number of **variations**: further forms of
the type that the ECharts gallery is known for, such as a waterfall or a
population pyramid under `bar`. A variation has no `tier` key, and its title
names the form first. The upstream gallery only served as a list of forms;
charts and data are our own.

## Types

The catalogue covers every series type of the bundled Apache ECharts 6.1.0 that
works offline from JSON, plus three compositions: multiple grids and axes,
dataset with transforms, and the matrix coordinate system that ECharts 6 adds.
Types are ordered from most common to most exotic.

Two kinds of chart are left out: `custom` series need a JavaScript `renderItem`
function, which JSON can't express, and `map` series and `geo` components need
GeoJSON registered with `registerMap`, which the package doesn't bundle.

## Manifest

`catalog.json` (UTF-8, 2-space indentation) lists the types and their examples:

```json
{
  "schemaVersion": 1,
  "engine": "echarts",
  "tiers": ["simple", "advanced", "showcase"],
  "types": [
    {
      "id": "line",
      "title": "Line",
      "symbol": "chart.line.uptrend.xyaxis",
      "summary": "Values connected in order, for trends over time or any ordered axis.",
      "examples": [
        {
          "file": "line/simple-morning-temperatures.json",
          "tier": "simple",
          "title": "Morning temperatures",
          "summary": "One line of seven daily readings on a category axis.",
          "features": ["category axis", "value axis", "single series"],
          "darkSafe": true,
          "size": [760, 480]
        }
      ]
    }
  ]
}
```

- `id` is the folder name; `symbol` is an SF Symbols 6 name.
- `file` is `<type-id>/<tier>-<slug>.json`, or
  `<type-id>/variation-<slug>.json` for an entry without a `tier`.
- `features` lists 2 to 6 options the example demonstrates, so a reader can
  find "how do I do X".
- `darkSafe` is `true` when the example reads well with `EChartsTheme.dark`.
- `size` is the width and height in points the example is designed for; pass it
  as `EChartsOptions(width:height:)`. The default is 760 × 480.

## Writing an example

Each file is one JSON object of ECharts options that renders on its own:

- **JSON only.** No functions; use string templates such as `"{b}: {c}"` for
  formatters. No URLs, `image://` or `data:` strings, and no `link` or
  `sublink` keys: the package rejects them. The one exception is
  `axisPointer.link`, which links axis pointers across grids.
- **Colours.** The package's default `lockTheme` ignores the top-level
  `backgroundColor`, `darkMode` and `textStyle`, so leave the background, text
  and axes to the theme. A top-level `color` palette applies; so do colours on
  a series, on `itemStyle` and on a visual map.
- **Dark mode.** Leave text colours to the theme, or put light text on a
  coloured fill of its own. Use neutral greys with transparency, such as
  `rgba(128, 128, 128, 0.25)`, for tracks, grids and borders.
- **Shared palette.** Showcase examples use the palette shared by the Swift
  diagram packages: indigo `#4F46E5`, teal `#0D9488`, coral `#F97362`, amber
  `#F59E0B`, violet `#8B5CF6`, sky `#0EA5E9` and rose `#E11D48`.
- **Original content.** Invented, plausible data; no real companies, brands or
  people; nothing copied from the ECharts documentation or examples.
- **Formatting.** 2-space indentation and a final newline, as
  `JSON.stringify(value, null, 2)` writes it.

To add an example, add the file, list it in `catalog.json` (tiers in order,
then variations), and run the tests: `CatalogTests` checks the manifest, that every file is listed,
that every chart passes the package's checks, and renders each one to SVG in
the light and dark themes and to PDF artwork at its size.

```sh
swift test --filter Catalog
```
