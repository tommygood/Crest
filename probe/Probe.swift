import UIKit
import WebKit

final class CaseInsensitiveSearchOptions: UITextSearchOptions {
    override var stringCompareOptions: NSString.CompareOptions { .caseInsensitive }
}

@MainActor
final class Collector: NSObject, UITextSearchAggregator {
    var ranges: [UITextRange] = []
    var done: (() -> Void)?
    var allFoundRanges: NSOrderedSet { NSOrderedSet(array: ranges) }
    func foundRange(_ range: UITextRange, searchString: String, document: AnyHashable??) { ranges.append(range) }
    func finishedSearching() { done?() }
    func invalidateFoundRange(_ range: UITextRange, document: AnyHashable??) {}
    func invalidate() {}
}

@MainActor func probe(_ webView: WKWebView) {
    guard let s = webView as? UITextSearching else { return }
    let c = Collector()
    s.performTextSearch(queryString: "x", options: CaseInsensitiveSearchOptions(), resultAggregator: c)
    s.decorate(foundTextRange: c.ranges[0], document: nil, usingStyle: .highlighted)
    s.scrollRangeToVisible?(c.ranges[0], inDocument: nil)
    s.clearAllDecoratedFoundText()
}
