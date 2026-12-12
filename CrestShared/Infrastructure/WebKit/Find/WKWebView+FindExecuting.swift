import WebKit

/// WebKit's public find reports only whether a match was found; it has no
/// match count, so results carry none.
extension WKWebView: BrowserFindExecuting {
    // MARK: - Static Variables

    #if os(iOS)
        private static let findWorld = WKContentWorld.world(name: "com.pauldavis.crest.find-in-page")

        /// Marks the match find just selected and centers it in its scroller.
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

        private static let clearFindMatchScript = """
            (() => { if (window.CSS && CSS.highlights) CSS.highlights.delete('crest-find'); })()
            """
    #endif

    // MARK: - Actions - Finding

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
                evaluateJavaScript(Self.clearFindMatchScript, in: nil, in: Self.findWorld) { _ in }
            }
        #endif
        find(query, configuration: native) { [weak self] result in
            #if os(iOS)
                // On iOS only WebKit's find indicator reveals a match, and the
                // public API can't ask for it: find selects the match unseen.
                if result.matchFound {
                    self?.evaluateJavaScript(Self.revealFindMatchScript, in: nil, in: Self.findWorld) { _ in }
                }
            #endif
            completion(BrowserFindResult(matchFound: result.matchFound))
        }
    }
}
