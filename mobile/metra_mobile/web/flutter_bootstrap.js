{{flutter_js}}
{{flutter_build_config}}

// Keep CanvasKit bundled with the Web build. Do not fall back to Google's CDN.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "canvaskit/",
  },
});
