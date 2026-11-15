/* ---------------------------------------------------------------
   只在含公式的页面加载 MathJax。
   Material 的 extra_javascript 是每页都加载的，而真正有公式的只有
   《编程原本》等少数页面，所以这里按需注入 CDN 脚本，避免每页拖 1.5 MB。
   --------------------------------------------------------------- */
(function () {
  var CDN = "https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-mml-chtml.js";

  function configure() {
    window.MathJax = {
      tex: {
        inlineMath: [["\\(", "\\)"], ["$", "$"]],
        displayMath: [["\\[", "\\]"], ["$$", "$$"]],
        processEscapes: true,
        processEnvironments: true
      },
      options: {
        // 只处理 arithmatex 生成的容器，别去碰正文里其他 $ 符号
        ignoreHtmlClass: ".*|",
        processHtmlClass: "arithmatex"
      }
    };
  }

  function typeset() {
    if (window.MathJax && window.MathJax.typesetPromise) {
      window.MathJax.startup.output.clearCache();
      window.MathJax.typesetClear();
      window.MathJax.texReset();
      window.MathJax.typesetPromise();
    }
  }

  function ensure() {
    if (!document.querySelector(".arithmatex")) return;
    if (!window.MathJax) configure();
    if (window.MathJax.startup) { typeset(); return; }
    if (document.getElementById("mathjax-script")) return;
    var s = document.createElement("script");
    s.id = "mathjax-script";
    s.async = true;
    s.src = CDN;
    s.onload = typeset;
    document.head.appendChild(s);
  }

  // Material 的即时导航：每次换页都会重新触发
  if (typeof document$ !== "undefined") {
    document$.subscribe(ensure);
  } else {
    document.addEventListener("DOMContentLoaded", ensure);
  }
})();
