{{flutter_js}}
{{flutter_build_config}}

// ئەنجینی CanvasKit لە هەمان ماڵپەڕەوە بار دەکرێت، نەک لە gstatic.com
// (ئەگەر گووگڵ بلۆک یان خاو بێت، ئەپەکە هەر دەکرێتەوە)
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "canvaskit/",
  },
});
