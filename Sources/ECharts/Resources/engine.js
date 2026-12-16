// SPDX-License-Identifier: Apache-2.0
// Runs Apache ECharts in a bare JavaScriptCore context: no DOM, no timers, no network.
// Loaded before echarts.min.js. Called with arguments only; chart JSON is never part of a script.
'use strict';

// JavaScriptCore has no console or timers. Server-side rendering never needs a timer to fire.
if (typeof console === 'undefined') {
  globalThis.console = { log() {}, warn() {}, error() {}, info() {}, debug() {} };
}
if (typeof setTimeout === 'undefined') {
  globalThis.setTimeout = function () { return 0; };
  globalThis.clearTimeout = function () {};
  globalThis.setInterval = function () { return 0; };
  globalThis.clearInterval = function () {};
}
if (typeof requestAnimationFrame === 'undefined') {
  globalThis.requestAnimationFrame = function () { return 0; };
  globalThis.cancelAnimationFrame = function () {};
}

// Layouts such as the force graph call Math.random; reseed it before every chart.
let randomState = 0;
Math.random = function () {
  randomState = (randomState + 0x6D2B79F5) | 0;
  let t = randomState;
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
function reseed() { randomState = 0x5eed; }

// Text is measured by the host (CoreText) when it provides __measureText, so layout matches the fonts that draw it.
let platformReady = false;
function preparePlatform() {
  if (platformReady) { return; }
  if (typeof globalThis.__measureText === 'function') {
    echarts.setPlatformAPI({
      measureText: function (text, font) {
        return { width: globalThis.__measureText(String(text), String(font || '')) };
      },
    });
  }
  platformReady = true;
}

// Theme keys the chart may not set while the theme is locked. The top-level `color` palette isn't one: it only
// colours the series, as a `color` on each series would, while the background, text and axes stay the theme's.
const LOCKED_KEYS = ['backgroundColor', 'darkMode', 'textStyle'];

function customTheme(colors) {
  const text = colors.text;
  const axis = colors.axis;
  const grid = colors.grid;
  const theme = { backgroundColor: colors.background || 'transparent' };
  if (colors.palette && colors.palette.length) { theme.color = colors.palette.slice(); }
  if (text) {
    theme.textStyle = { color: text };
    theme.title = { textStyle: { color: text }, subtextStyle: { color: text } };
    theme.legend = { textStyle: { color: text } };
  }
  const axisStyle = {};
  if (axis) { axisStyle.axisLine = { lineStyle: { color: axis } }; axisStyle.axisTick = { lineStyle: { color: axis } }; }
  if (text) { axisStyle.axisLabel = { color: text }; axisStyle.nameTextStyle = { color: text }; }
  if (grid) { axisStyle.splitLine = { lineStyle: { color: grid } }; }
  for (const key of ['categoryAxis', 'valueAxis', 'logAxis', 'timeAxis']) { theme[key] = axisStyle; }
  return theme;
}

// ECharts names clip paths, gradients and CSS classes after a page-global instance counter (zr<N>-…).
// Rename them in document order so the same input gives the same SVG, scoped by the caller's prefix.
function canonicalize(svg, prefix) {
  const names = new Map();
  const renamed = svg.replace(/zr\d+-[A-Za-z]+-?\d+/g, function (name) {
    if (!names.has(name)) { names.set(name, prefix + '-' + (names.size + 1)); }
    return names.get(name);
  });
  return renamed.replace(/^<svg /, '<svg id="' + prefix + '" ');
}

// zrender's SVG serializer writes attribute values unescaped, so a chart string such as a color or font family
// could close the attribute and add its own. Serialize zrender's virtual nodes here instead: every attribute
// value and text is escaped, only plain attribute names that aren't event handlers are written, and style
// text can't close its element. Clean charts give the same bytes as renderToSVGString.
const XML_ESCAPES = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
function escapeXML(value) { return String(value).replace(/[&<>"']/g, function (c) { return XML_ESCAPES[c]; }); }
const ATTRIBUTE_NAME = /^(?!on)[A-Za-z_][-A-Za-z0-9_:.]*$/i;
// zrender writes CSS as CDATA. Keep the section from ending early, in XML or in an HTML page.
function styleText(text) {
  const cdata = /^<!\[CDATA\[([\s\S]*)\]\]>$/.exec(text);
  if (!cdata) { return escapeXML(text); }
  return '<![CDATA[' + cdata[1].replace(/\]\]>/g, ']]\\3E ').replace(/<\//g, '<\\/') + ']]>';
}
function serialize(node) {
  const parts = [];
  const attrs = node.attrs || {};
  for (const name in attrs) {
    const value = attrs[name];
    if (value === false || !ATTRIBUTE_NAME.test(name)) { continue; }
    parts.push(value === true || value == null ? name : name + '="' + escapeXML(value) + '"');
  }
  const text = node.text == null ? '' : String(node.text);
  const body = node.tag === 'style' ? styleText(text) : escapeXML(text);
  const children = node.children ? '\n' + node.children.map(serialize).join('\n') + '\n' : '';
  return '<' + node.tag + ' ' + parts.join(' ') + '>' + body + children + '</' + node.tag + '>';
}

function failure(message) { return { error: String(message) }; }

// options: { width, height, theme: 'default' | 'dark' | 'custom', colors, fontFamily, lockTheme, idPrefix }
globalThis.echartsSVG = function (source, options) {
  preparePlatform();
  let option;
  try {
    option = JSON.parse(source);
  } catch (e) {
    return failure('The chart is not valid JSON: ' + (e && e.message ? e.message : e));
  }
  if (option === null || typeof option !== 'object' || Array.isArray(option)) {
    return failure('The chart must be a JSON object of ECharts options');
  }
  if (options.lockTheme) {
    for (const key of LOCKED_KEYS) { delete option[key]; }
  }
  option.animation = false;
  const textStyle = option.textStyle && typeof option.textStyle === 'object' ? option.textStyle : {};
  if (textStyle.fontFamily === undefined) { textStyle.fontFamily = options.fontFamily; }
  option.textStyle = textStyle;
  let themeName = null;
  if (options.theme === 'dark') { themeName = 'dark'; }
  if (options.theme === 'custom') {
    themeName = 'swift-echarts-custom';
    echarts.registerTheme(themeName, customTheme(options.colors || {}));
  }
  const hasThemeBackground = options.theme === 'custom' && options.colors && options.colors.background;
  if (option.backgroundColor === undefined && !hasThemeBackground) { option.backgroundColor = 'transparent'; }

  const series = Array.isArray(option.series) ? option.series : (option.series ? [option.series] : []);
  reseed();
  let chart = null;
  let svg;
  try {
    chart = echarts.init(null, themeName, { renderer: 'svg', ssr: true, width: options.width, height: options.height });
    chart.setOption(option);
    const known = chart.getModel().getSeriesCount();
    if (known < series.length) {
      const types = series.map(function (s) { return s && s.type; }).filter(Boolean);
      return failure('Unknown or unsupported series type in ' + JSON.stringify(types));
    }
    // The same settings as renderToSVGString.
    svg = serialize(chart.getZr().painter.renderToVNode({ animation: true, emphasis: true, willUpdate: false, compress: true, useViewBox: true }));
  } catch (e) {
    return failure('ECharts could not build the chart: ' + (e && e.message ? e.message : e));
  } finally {
    if (chart) { chart.dispose(); }
  }
  return { svg: canonicalize(svg, options.idPrefix) };
};

// The registered series types the bundled build supports, for documentation and tests.
globalThis.echartsVersion = function () { return echarts.version; };
