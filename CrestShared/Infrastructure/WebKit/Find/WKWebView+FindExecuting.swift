import WebKit

/// WebKit's public find reports only whether a match was found; it has no
/// match count, so results carry none.
extension WKWebView: BrowserFindExecuting {
    func performFind(
        _ query: String,
        configuration: BrowserFindConfiguration,
        completion: @escaping @MainActor (BrowserFindResult) -> Void
    ) {
        let native = WKFindConfiguration()
        native.backwards = configuration.backwards
        native.caseSensitive = configuration.caseSensitive
        native.wraps = true
        #if os(iOS)
            if query.isEmpty {
                evaluateJavaScript(Self.clearFindHighlightScript, in: nil, in: .defaultClient) { _ in }
            }
        #endif
        find(query, configuration: native) { [weak self] result in
            #if os(iOS)
                // On iOS the public find selects the match but neither paints nor
                // reveals it: WebKit scrolls the main frame only from its find
                // indicator (FindIndicatorIOS::update -> SmartMagnificationController
                // ::ScrollToRect), which WKFindConfiguration cannot ask for. So
                // reveal and mark the selected match from the page instead.
                if result.matchFound {
                    self?.evaluateJavaScript(Self.revealFindMatchScript, in: nil, in: .defaultClient) { _ in }
                }
            #endif
            completion(BrowserFindResult(matchFound: result.matchFound))
        }
    }

    #if os(iOS)
        /// Scrolls the selection WebKit's find just made to the middle of its
        /// scroller and marks it with a CSS custom highlight.
        private static let revealFindMatchScript = """
            (() => {
              const s = getSelection();
              if (!s || !s.rangeCount) return false;
              const r = s.getRangeAt(0);
              const n = r.startContainer;
              const el = n.nodeType === Node.ELEMENT_NODE ? n : n.parentElement;
              if (!el) return false;
              if (window.CSS && CSS.highlights && window.Highlight) {
                CSS.highlights.set('crest-find', new Highlight(r.cloneRange()));
                if (!document.getElementById('crest-find-style')) {
                  const st = document.createElement('style');
                  st.id = 'crest-find-style';
                  st.textContent = '::highlight(crest-find){background-color:#ffd60a;color:#000}';
                  (document.head || document.documentElement).appendChild(st);
                }
              }
              el.scrollIntoView({ block: 'center', inline: 'nearest' });
              return true;
            })()
            """

        private static let clearFindHighlightScript = """
            (() => { if (window.CSS && CSS.highlights) CSS.highlights.delete('crest-find'); })()
            """
    #endif
}
