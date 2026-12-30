import CoreGraphics

@main
struct WindowPreviewMatcherTests {
    static func main() {
        let pid: pid_t = 42
        let first = CGRect(x: 10, y: 20, width: 900, height: 700)
        let second = CGRect(x: 90, y: 120, width: 900, height: 700)
        let requests = [
            WindowPreviewRequest(index: 0, processID: pid, frame: first, title: "New Tab - Chrome"),
            WindowPreviewRequest(index: 1, processID: pid, frame: second, title: "New Tab - Chrome")
        ]
        let candidates = [
            WindowPreviewCandidate(windowID: 100, processID: pid, frame: first,
                                   title: "New Tab", isOnScreen: false),
            WindowPreviewCandidate(windowID: 101, processID: pid, frame: second,
                                   title: "New Tab", isOnScreen: false),
            WindowPreviewCandidate(windowID: 102, processID: pid, frame: first,
                                   title: "New Tab", isOnScreen: true)
        ]
        let matched = WindowPreviewMatcher.match(requests, to: candidates)
        precondition(matched[0] == 100 && matched[1] == 101)

        let ambiguous = WindowPreviewMatcher.match([requests[0]], to: [candidates[0],
            WindowPreviewCandidate(windowID: 103, processID: pid, frame: first,
                                   title: "New Tab", isOnScreen: false)])
        precondition(ambiguous.isEmpty)

        let reused = WindowPreviewMatcher.match([requests[0],
            WindowPreviewRequest(index: 2, processID: pid, frame: first, title: "New Tab - Chrome")],
            to: [candidates[0]])
        precondition(reused.isEmpty)

        let wrongTitle = WindowPreviewCandidate(windowID: 104, processID: pid, frame: first,
                                                title: "Private Document", isOnScreen: false)
        precondition(WindowPreviewMatcher.match([requests[0]], to: [wrongTitle]).isEmpty)
        let missingTitle = WindowPreviewCandidate(windowID: 105, processID: pid, frame: first,
                                                  title: nil, isOnScreen: false)
        precondition(WindowPreviewMatcher.match([requests[0]], to: [missingTitle]).isEmpty)
        // An exact ID tells apart windows that otherwise look the same.
        let twinFrame = CGRect(x: 0, y: 0, width: 800, height: 600)
        let twins = [1, 2].map { WindowPreviewCandidate(windowID: $0, processID: 7, frame: twinFrame,
                                                        title: "New tab", isOnScreen: false) }
        func twin(_ index: Int, id: CGWindowID, process: pid_t = 7) -> WindowPreviewRequest {
            WindowPreviewRequest(index: index, processID: process, frame: twinFrame, title: "New tab", windowID: id)
        }
        precondition(WindowPreviewMatcher.match([twin(0, id: 2), twin(1, id: 1)], to: twins) == [0: 2, 1: 1])
        precondition(WindowPreviewMatcher.match([twin(0, id: 0)], to: twins).isEmpty)
        precondition(WindowPreviewMatcher.match([twin(0, id: 2, process: 8)], to: twins).isEmpty)
        print("WindowPreviewMatcherTests passed")
    }
}
