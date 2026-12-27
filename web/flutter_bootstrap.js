{{flutter_js}}
{{flutter_build_config}}

window.addEventListener('flutter-first-frame', () => {
  if (document.getElementById('boot-meter')?.getAttribute('aria-valuenow') === '3') {
    window.boardStage(4, '正在同步班级数据');
  }
}, {once:true});
_flutter.loader.load({
  onEntrypointLoaded: async (initializer) => {
    try {
      window.boardStage(2, '正在初始化绘图引擎');
      const engine = await initializer.initializeEngine();
      window.boardStage(3, '正在准备字体与主题');
      await engine.runApp();
    } catch (err) {
      window.boardStage(0, '看板启动失败，请重试');
      console.error(err);
    }
  },
  config: {
    canvasKitBaseUrl: new URL('./canvaskit/', document.baseURI).href,
    fontFallbackBaseUrl: new URL('./fonts/', document.baseURI).href,
  },
});
