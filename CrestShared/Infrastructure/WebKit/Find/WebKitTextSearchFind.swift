#if os(iOS)
    import UIKit
    import WebKit

    /// Find on iPhone and iPad through the text search WebKit gives its own find
    /// navigator. `WKWebView.find` selects a match there without revealing or
    /// marking it; this search marks every match, scrolls to the current one and
    /// counts them, as find does on the Mac.
    @MainActor
    final class WebKitTextSearchFind: BrowserFindExecuting {
        // MARK: - Types

        /// What the open search looks for, so finding it again steps through it.
        private struct Search: Equatable {
            let query: String
            let caseSensitive: Bool
            let url: URL?
        }

        /// Search options that match case, which the system's default options
        /// ignore.
        private final class CaseSensitiveOptions: UITextSearchOptions {
            override var stringCompareOptions: NSString.CompareOptions { [] }
        }

        // MARK: - Static Variables

        /// How often, and for how long, a search is checked for its results:
        /// the session reports them without saying when they arrive.
        private static let resultPollInterval: Duration = .milliseconds(30)
        private static let resultWaitLimit: Duration = .milliseconds(600)

        // MARK: - Variables

        private let webView: WKWebView
        private var interaction: UIFindInteraction?
        private var session: UIFindSession?
        private var search: Search?
        private var generation = 0

        // MARK: - Initializers

        init(webView: WKWebView) {
            self.webView = webView
        }

        // MARK: - Actions - Finding

        func performFind(
            _ query: String,
            configuration: BrowserFindConfiguration,
            completion: @escaping @MainActor (BrowserFindResult) -> Void
        ) {
            generation &+= 1
            guard !query.isEmpty else {
                end()
                completion(.notFound)
                return
            }
            guard let session = session ?? begin() else {
                webView.performFind(query, configuration: configuration, completion: completion)
                return
            }

            let next = Search(query: query, caseSensitive: configuration.caseSensitive, url: webView.url)
            if next == search, session.resultCount > 0 {
                session.highlightNextResult(in: configuration.backwards ? .backward : .forward)
                completion(Self.result(of: session))
                return
            }

            search = next
            session.performSearch(
                query: query, options: configuration.caseSensitive ? CaseSensitiveOptions() : nil)
            let requestGeneration = generation
            Task { [weak self] in
                await self?.awaitResults(of: session, for: requestGeneration, completion: completion)
            }
        }

        // MARK: - Actions - Session

        /// Opens the session WebKit's find navigator would, with its page
        /// overlay, or nil where the web view offers none.
        private func begin() -> UIFindSession? {
            guard let delegate = webView as? UIFindInteractionDelegate else { return nil }
            let interaction = UIFindInteraction(sessionDelegate: delegate)
            guard let session = delegate.findInteraction(interaction, sessionFor: webView) else { return nil }
            delegate.findInteraction?(interaction, didBegin: session)
            self.interaction = interaction
            self.session = session
            return session
        }

        /// Clears the marks and the overlay the session put on the page.
        private func end() {
            search = nil
            guard let session, let interaction else { return }
            session.invalidateFoundResults()
            (webView as? UIFindInteractionDelegate)?.findInteraction?(interaction, didEnd: session)
            self.session = nil
            self.interaction = nil
        }

        /// Reports the search once the session has counted and highlighted its
        /// matches, or as not found if none arrive in time. A newer search
        /// retires this one.
        private func awaitResults(
            of session: UIFindSession,
            for requestGeneration: Int,
            completion: @escaping @MainActor (BrowserFindResult) -> Void
        ) async {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: Self.resultWaitLimit)
            while clock.now < deadline {
                try? await Task.sleep(for: Self.resultPollInterval)
                guard generation == requestGeneration else { return }
                if session.resultCount > 0, session.highlightedResultIndex != NSNotFound {
                    completion(Self.result(of: session))
                    return
                }
            }
            guard generation == requestGeneration else { return }
            completion(session.resultCount > 0 ? Self.result(of: session) : .notFound)
        }

        /// The session's count, with its highlighted match counted from 1, or
        /// none when it highlights nothing.
        private static func result(of session: UIFindSession) -> BrowserFindResult {
            let highlighted = session.highlightedResultIndex
            return BrowserFindResult(
                matchCount: session.resultCount,
                activeMatch: highlighted == NSNotFound ? 0 : highlighted + 1)
        }
    }
#endif
