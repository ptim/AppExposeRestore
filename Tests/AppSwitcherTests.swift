import Foundation

@main
struct AppSwitcherTests {
    static func main() {
        let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        let first = URL(fileURLWithPath: "/Applications/Demo.app")
        let second = URL(fileURLWithPath: "/Users/Shared/Demo.app")
        let apps = [
            AppSwitcher.Candidate(processID: 1, url: finder, name: "Finder"),
            AppSwitcher.Candidate(processID: 2, url: first, name: "Demo"),
            AppSwitcher.Candidate(processID: 3, url: second, name: "Demo")
        ]
        func match(_ url: URL?, _ title: String?) -> pid_t? {
            AppSwitcher.match(AppSwitcher.Entry(url: url, title: title), to: apps)
        }
        precondition(match(second, "Demo") == 3)
        precondition(match(URL(string: "file:///Applications/Demo.app/"), nil) == 2)
        precondition(match(nil, "Finder") == 1)
        precondition(match(nil, "Demo") == nil)
        precondition(match(nil, nil) == nil)
        precondition(match(nil, "Missing") == nil)
        // Two copies of one bundle are ambiguous, even if the name is unique.
        let twins = [AppSwitcher.Candidate(processID: 4, url: first, name: "A"),
                     AppSwitcher.Candidate(processID: 5, url: first, name: "B")]
        precondition(AppSwitcher.match(.init(url: first, title: "A"), to: twins) == nil)
        print("AppSwitcherTests passed")
    }
}
