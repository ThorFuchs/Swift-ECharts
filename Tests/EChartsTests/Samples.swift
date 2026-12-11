// SPDX-License-Identifier: Apache-2.0

/// Charts of the common series types, as JSON.
enum Samples {
    static let bar = #"{"title": {"text": "Weekly sales"}, "xAxis": {"data": ["Mon", "Tue", "Wed", "Thu", "Fri"]}, "yAxis": {}, "series": [{"type": "bar", "data": [5, 20, 36, 10, 10]}]}"#
    static let line = #"{"xAxis": {"type": "category", "data": ["Q1", "Q2", "Q3", "Q4"]}, "yAxis": {"type": "value"}, "series": [{"type": "line", "smooth": true, "data": [1.5, 3.2, 2.1, 4.8]}]}"#
    static let pie = #"{"legend": {}, "series": [{"type": "pie", "radius": "50%", "data": [{"value": 1048, "name": "Search"}, {"value": 735, "name": "Direct"}, {"value": 580, "name": "Email"}]}]}"#
    static let scatter = #"{"xAxis": {}, "yAxis": {}, "series": [{"type": "scatter", "data": [[10, 8.04], [8, 6.95], [13, 7.58], [9, 8.81]]}]}"#
    static let radar = #"{"radar": {"indicator": [{"name": "Speed", "max": 5}, {"name": "Power", "max": 5}, {"name": "Range", "max": 5}]}, "series": [{"type": "radar", "data": [{"value": [4, 3, 5]}]}]}"#
    static let force = #"{"series": [{"type": "graph", "layout": "force", "roam": false, "data": [{"name": "A"}, {"name": "B"}, {"name": "C"}, {"name": "D"}], "links": [{"source": "A", "target": "B"}, {"source": "B", "target": "C"}, {"source": "C", "target": "D"}]}]}"#
    static let sankey = #"{"series": [{"type": "sankey", "data": [{"name": "a"}, {"name": "b"}, {"name": "c"}], "links": [{"source": "a", "target": "b", "value": 5}, {"source": "a", "target": "c", "value": 3}]}]}"#
    static let heatmap = #"{"xAxis": {"type": "category", "data": ["a", "b"]}, "yAxis": {"type": "category", "data": ["x", "y"]}, "visualMap": {"min": 0, "max": 10, "show": false}, "series": [{"type": "heatmap", "data": [[0, 0, 1], [0, 1, 5], [1, 0, 7], [1, 1, 10]]}]}"#
    static let gauge = #"{"series": [{"type": "gauge", "data": [{"value": 62, "name": "Score"}]}]}"#
    static let treemap = #"{"series": [{"type": "treemap", "data": [{"name": "A", "value": 10}, {"name": "B", "value": 6, "children": [{"name": "B1", "value": 4}, {"name": "B2", "value": 2}]}]}]}"#
    static let candlestick = #"{"xAxis": {"data": ["d1", "d2", "d3"]}, "yAxis": {}, "series": [{"type": "candlestick", "data": [[20, 34, 10, 38], [40, 35, 30, 50], [31, 38, 33, 44]]}]}"#
    static let funnel = #"{"series": [{"type": "funnel", "data": [{"value": 60, "name": "Visit"}, {"value": 40, "name": "Inquiry"}, {"value": 20, "name": "Order"}]}]}"#

    static let all: [(String, String)] = [
        ("bar", bar), ("line", line), ("pie", pie), ("scatter", scatter), ("radar", radar), ("force", force),
        ("sankey", sankey), ("heatmap", heatmap), ("gauge", gauge), ("treemap", treemap), ("candlestick", candlestick), ("funnel", funnel),
    ]
}
