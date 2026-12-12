# Security and limits

Understand what a chart can do and the bounds on its work.

## Input

A chart is JSON, so it can't contain JavaScript functions, and ECharts runs
with animation off. Before ECharts sees a chart,
[Swift-JSON](https://github.com/ThorFuchs/Swift-JSON) parses it as strict
RFC 8259 JSON with finite limits; comments, trailing commas, `NaN` and duplicate
keys are errors with a position. Then the package rejects any string
that refers to an external resource (`http:`, `https:`, `data:`, `file:`,
`image://`, `//`, `javascript:` or `url(`) and the `link` and `sublink` keys,
so a chart never loads anything and its SVG contains no external references.
Strings that only mention a URL in the middle of a title are text and are allowed.

## Output

The package writes the SVG itself from ECharts' drawing tree, because ECharts'
own SVG writer doesn't escape attribute values. Every attribute value and text
is escaped, event-handler attributes are never written, and the style sheet
can't end its element early, so no string in a chart can add markup to the SVG.

## Engines

JavaScriptCore runs the bundled ECharts with no DOM, no network and no file
access; the only host function it receives measures text with CoreText.
Swift-VectorKit, on macOS and iOS, draws the finished SVG to PDF without a
DTD, network or file access. On visionOS, WebKit draws it instead; its page loads bundled resources under a
restrictive Content Security Policy, a content rule blocks HTTP and HTTPS, and
navigation away from the page is rejected.

These layers reduce exposure but aren't a general-purpose sandbox. Apps that
accept untrusted charts should apply their own size and resource policies.

## Limits

``EChartsRenderer/maximumSourceLength`` is 1,000,000 Swift characters, JSON
nesting is limited to 128 levels, Swift-JSON's resource limits bound the
parser's memory and work, and a chart is at most
``EChartsOptions/maximumDimension`` points wide and high. JavaScriptCore has no
deadline; very large data sets take correspondingly long. Waiting for WebKit is
limited to 60 seconds, and loading, drawing and PDF creation each have a
30-second deadline.
