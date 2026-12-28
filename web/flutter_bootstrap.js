{{flutter_js}}
{{flutter_build_config}}

window.addEventListener('flutter-first-frame', () => {
  const cur = Number(document.getElementById('boot-meter')?.getAttribute('aria-valuenow') || 0);
  if (cur >= 1 && cur < 4) {
    window.boardStage(4, '正在同步班级作业');
  }
}, { once: true });

Promise.resolve(_flutter.loader.load({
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
})).catch((err) => {
  window.boardStage(0, '核心资源加载失败，请检查网络');
  console.error(err);
});
