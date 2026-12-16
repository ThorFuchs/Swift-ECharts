# Known upstream issues

Problems in the bundled [Apache ECharts](https://github.com/apache/echarts)
that this package doesn't patch, because it ships the engine unchanged. Each
entry names the engine version, the symptom, a minimal chart that shows it and
what to do instead.

## Chord labels are hard to read in the light theme

- **Engine:** Apache ECharts 6.1.0 (the chord series is new in 6.0).
- **Symptom:** The chord series shows its node labels outside the ring by
  default, without a label colour, so each label takes its node's colour. In
  the default (light) theme, several palette colours are too light for text on
  a white or transparent background: `#b6d634` has a contrast ratio of 1.7:1
  and `#ffd10a` of 1.5:1 against white, well below the 4.5:1 that WCAG asks
  for body text. The dark theme sets a light grey label colour, so dark charts
  read well.
- **Minimal chart:**

  ```json
  {
    "series": [{
      "type": "chord",
      "data": [{"name": "Alpha"}, {"name": "Beta"}, {"name": "Gamma"}],
      "links": [
        {"source": "Alpha", "target": "Beta", "value": 3},
        {"source": "Beta", "target": "Gamma", "value": 2},
        {"source": "Gamma", "target": "Alpha", "value": 1}
      ]
    }]
  }
  ```

  Render it with the default theme: the label "Beta" is drawn in `#b6d634`
  on the transparent background.
- **What to do:** Set `label.color` on the series to a colour that reads on
  the app's background, or pass a darker palette with a custom theme or a
  top-level `color`. A fixed label colour isn't adjusted for the dark theme,
  so choose it per theme. The package keeps ECharts' defaults unchanged.
