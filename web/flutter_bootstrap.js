{{flutter_js}}
{{flutter_build_config}}

// No service worker; CanvasKit / Skwasm are loaded from the local
// "canvaskit/" folder next to index.html (works from any sub-path).
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "canvaskit/",
  },
});
