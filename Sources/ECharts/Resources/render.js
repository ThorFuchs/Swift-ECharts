// SPDX-License-Identifier: Apache-2.0
// Shows one SVG made by engine.js in JavaScriptCore so WebKit can draw it to PDF.
// Called with arguments only (callAsyncJavaScript); the SVG is never part of a script.
'use strict';

window.showSVG = async function (svg) {
  const box = document.getElementById('box');
  box.textContent = '';
  const parsed = new DOMParser().parseFromString(svg, 'image/svg+xml');
  const root = parsed.documentElement;
  if (!root || root.nodeName !== 'svg' || parsed.getElementsByTagName('parsererror').length) {
    return { error: 'the SVG could not be parsed' };
  }
  box.appendChild(document.importNode(root, true));
  await document.fonts.ready;
  const r = box.firstElementChild.getBoundingClientRect();
  return { x: r.left, y: r.top, width: r.width, height: r.height };
};
