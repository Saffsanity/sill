// Thanks (Sources/SillMenuBar/Thanks.swift) against site/contribute.html, and its rules (issue #154). The list is
// built into both apps from Thanks.swift and shown on the site from the page: this fails while they differ, naming
// the first difference, so the release that refreshes one refreshes the other (docs/release-checklist.md, part 2).
//   swiftc -O Sources/SillMenuBar/Thanks.swift Tests/checks/thanks/main.swift -o .build/checks/thanks/check && .build/checks/thanks/check site/contribute.html
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") } }

// MARK: - The page

let pagePath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "site/contribute.html"
guard let page = try? String(contentsOfFile: pagePath, encoding: .utf8) else {
    print("FAIL the page \(pagePath) could not be read"); exit(1)
}

/// The page between two markers, or "" when either is missing.
func between(_ text: String, _ start: String, _ end: String) -> String {
    guard let a = text.range(of: start), let b = text.range(of: end, range: a.upperBound..<text.endIndex) else { return "" }
    return String(text[a.upperBound..<b.lowerBound])
}
/// Every match of `pattern` in `text`, as its capture groups.
func matches(_ pattern: String, in text: String) -> [[String]] {
    let re = try! NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
    let ns = text as NSString
    return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
        (1..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }
}
/// HTML's escapes as the page could use them, back to their characters.
func unescaped(_ s: String) -> String {
    var t = s
    for (e, c) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&rsquo;", "’"), ("&nbsp;", "\u{00A0}"), ("&amp;", "&")] {
        t = t.replacingOccurrences(of: e, with: c)
    }
    return t
}
/// The first place two lists part, in words.
func firstDifference<T: Equatable>(_ app: [T], _ site: [T], _ say: (T) -> String) -> String {
    for i in 0..<max(app.count, site.count) {
        let a = i < app.count ? say(app[i]) : "nothing", s = i < site.count ? say(site[i]) : "nothing"
        if a != s { return "item \(i + 1): Thanks.swift has \(a), the page \(s)" }
    }
    return "none"
}

let sponsorsPart = between(page, "<h2 id=\"sponsors\">", "<h2 id=\"contributors\">")
let contributorsPart = between(page, "<h2 id=\"contributors\">", "</ul>")
check("the page has its Sponsors and its Contributors", !sponsorsPart.isEmpty && !contributorsPart.isEmpty)

// The sponsors: the paragraph of names after "As of ‹month›:".
let monthOnPage = matches(#"As of ([^:<]+):"#, in: sponsorsPart).first?.first ?? ""
check("the month: \"\(Thanks.asOf)\" here, \"\(monthOnPage)\" on the page", Thanks.asOf == monthOnPage)
let namesParagraph = matches(#"<p>(<a .*?)</p>"#, in: sponsorsPart).first?.first ?? ""
let siteSponsors = matches(#"<a href="https://github\.com/([^"/]+)">([^<]+)</a>"#, in: namesParagraph)
    .map { Thanks.Person(name: unescaped($0[1]), login: $0[0]) }
let say: (Thanks.Person) -> String = { "\($0.name) (\($0.login))" }
check("the sponsors: \(Thanks.sponsors.count) here, \(siteSponsors.count) on the page; first difference: \(firstDifference(Thanks.sponsors, siteSponsors, say))",
      Thanks.sponsors == siteSponsors && !siteSponsors.isEmpty)
let privateOnPage = matches(#"and ([a-z0-9-]+) more who sponsors? privately"#, in: namesParagraph).first?.first ?? "(none)"
check("the private sponsors: \(Thanks.privateSponsors) here (\"\(Thanks.words(Thanks.privateSponsors))\"), \"\(privateOnPage)\" on the page",
      Thanks.words(Thanks.privateSponsors) == privateOnPage)

// The contributors: one <li> each, "‹name›: ‹work›, ‹work› and ‹work›."
let siteContributors: [Thanks.Contributor] = matches(#"<li>(.*?)</li>"#, in: contributorsPart).compactMap { li in
    guard let head = matches(#"^\s*<a href="https://github\.com/([^"/]+)">([^<]+)</a>: (.*)$"#, in: li[0]).first else { return nil }
    let work = matches(#"<a href="https://github\.com/Saffsanity/sill/pull/(\d+)">([^<]+)</a>"#, in: head[2])
        .map { Thanks.Work(unescaped($0[1]), pull: Int($0[0]) ?? -1) }
    return Thanks.Contributor(Thanks.Person(name: unescaped(head[1]), login: head[0]), work)
}
check("every contributor's line on the page read (\(siteContributors.count) of \(matches(#"<li>"#, in: contributorsPart).count))",
      siteContributors.count == matches(#"<li>"#, in: contributorsPart).count && !siteContributors.isEmpty)
let sayContributor: (Thanks.Contributor) -> String = { c in
    "\(c.person.name) (\(c.person.login)): " + c.work.map { "\($0.title) #\($0.pull)" }.joined(separator: "; ")
}
check("the contributors: \(Thanks.contributors.count) here, \(siteContributors.count) on the page; first difference: \(firstDifference(Thanks.contributors, siteContributors, sayContributor))",
      Thanks.contributors == siteContributors)
// The page's own sentence for each contributor is the app's line, lower-case first letter aside.
check("each contributor's sentence on the page is what the app shows under the name",
      zip(Thanks.contributors, matches(#"<li>.*?</a>: (.*?)\.</li>"#, in: contributorsPart)).allSatisfy { c, m in
          let plain = unescaped(m[0].replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression))
          return Thanks.workLine(c.work).lowercased() == plain.lowercased()
      })

// MARK: - The list itself

check("no sponsor's account twice", Set(Thanks.sponsors.map { $0.login.lowercased() }).count == Thanks.sponsors.count)
check("no contributor's account twice", Set(Thanks.contributors.map { $0.person.login.lowercased() }).count == Thanks.contributors.count)
check("every name and every contribution has words, every pull request a number",
      (Thanks.sponsors + Thanks.contributors.map(\.person)).allSatisfy { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        && Thanks.contributors.allSatisfy { !$0.work.isEmpty && $0.work.allSatisfy { !$0.title.isEmpty && $0.pull > 0 } })
check("every account opens its GitHub page", (Thanks.sponsors + Thanks.contributors.map(\.person)).allSatisfy {
    Thanks.profile($0.login)?.absoluteString == "https://github.com/" + $0.login
})
check("no pull request credited twice", {
    let pulls = Thanks.contributors.flatMap { $0.work.map(\.pull) }
    return Set(pulls).count == pulls.count
}())
check("the private sponsors a count (0 or more)", Thanks.privateSponsors >= 0)

// MARK: - The rules

check("profile: a plain account", Thanks.profile("addhumal")?.absoluteString == "https://github.com/addhumal")
check("profile: hyphens inside, capitals and digits", Thanks.profile("Code-Tomato")?.absoluteString == "https://github.com/Code-Tomato"
      && Thanks.profile("K007-K") != nil && Thanks.profile("a") != nil && Thanks.profile(String(repeating: "a", count: 39)) != nil)
for bad in ["", "-addhumal", "addhumal-", "add--humal", "add humal", "add/humal", "addhumal?x=1", "わおん", "add.humal", "addhumal_",
            String(repeating: "a", count: 40), "sponsors/Saffsanity", "https://evil.example"] {
    check("profile: none for \"\(bad)\"", Thanks.profile(bad) == nil)
}
check("words: 0 to 20", (0...20).map(Thanks.words) == ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
      "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"])
check("words: tens and hyphens", Thanks.words(21) == "twenty-one" && Thanks.words(30) == "thirty" && Thanks.words(45) == "forty-five"
      && Thanks.words(58) == "fifty-eight" && Thanks.words(99) == "ninety-nine" && Thanks.words(70) == "seventy" && Thanks.words(83) == "eighty-three"
      && Thanks.words(64) == "sixty-four" && Thanks.words(90) == "ninety")
check("words: digits from 100, and for a negative", Thanks.words(100) == "100" && Thanks.words(123) == "123" && Thanks.words(-1) == "-1")
check("joined: none, one, two, three, four", Thanks.joined([]) == "" && Thanks.joined(["a"]) == "a" && Thanks.joined(["a", "b"]) == "a and b"
      && Thanks.joined(["a", "b", "c"]) == "a, b and c" && Thanks.joined(["a", "b", "c", "d"]) == "a, b, c and d")
check("workLine: a capital first", Thanks.workLine([Thanks.Work("pinch to zoom", pull: 1), Thanks.Work("hold, then drag", pull: 2)])
      == "Pinch to zoom and hold, then drag")
check("workLine: a first word with a capital inside kept as it is", Thanks.workLine([Thanks.Work("macOS’s own windows", pull: 1)]) == "macOS’s own windows"
      && Thanks.workLine([Thanks.Work("iPhone keys", pull: 1)]) == "iPhone keys" && Thanks.workLine([Thanks.Work("⌘ shortcuts", pull: 1)]) == "⌘ shortcuts")
check("workLine: one already a capital, and none", Thanks.workLine([Thanks.Work("Reverse Scrolling", pull: 1)]) == "Reverse Scrolling"
      && Thanks.workLine([]) == "")
check("workLine: the first contributor's", Thanks.workLine(Thanks.contributors[0].work).hasPrefix("The connect screen’s tiles and groups, pinch to zoom, ")
      && Thanks.workLine(Thanks.contributors[0].work).hasSuffix(" and fixes from an audit"))

// MARK: - The words

check("the row: \"Sponsors and Contributors\"", Thanks.Copy.rowTitle == "Sponsors and Contributors")
check("the row's footnote", Thanks.Copy.rowFootnote == "Thank you to everyone who sponsors Sill or has added to its code.")
check("the page's title and first line", Thanks.Copy.pageTitle == "Thank You"
      && Thanks.Copy.intro == "Sill is free and open source. These people help make it.")
check("the headers", Thanks.Copy.sponsorsHeader == "Sponsors" && Thanks.Copy.contributorsHeader == "Contributors")
check("the private line: none, one, sixteen, 120", Thanks.Copy.privateLine(0) == nil && Thanks.Copy.privateLine(-3) == nil
      && Thanks.Copy.privateLine(1) == "And one more who sponsors privately."
      && Thanks.Copy.privateLine(16) == "And sixteen more who sponsor privately."
      && Thanks.Copy.privateLine(120) == "And 120 more who sponsor privately.")
check("the private line in another language: the count in digits, one still a sentence of its own",
      Thanks.Copy.privateLine(16, english: false) == "And 16 more who sponsor privately." && Thanks.Copy.privateLine(2, english: false) == "And 2 more who sponsor privately."
      && Thanks.Copy.privateLine(1, english: false) == "And one more who sponsors privately." && Thanks.Copy.privateLine(0, english: false) == nil)
check("the private line says the page's count", Thanks.Copy.privateLine(Thanks.privateSponsors).map { $0.contains(" " + privateOnPage + " more") } ?? false)
check("the sponsors' footnote", Thanks.Copy.sponsorsFootnote(asOf: Thanks.asOf)
      == "As of December 2026. Sponsors who make their sponsorship public on GitHub are listed by the name they show there.")
check("the contributors' footnote", Thanks.Copy.contributorsFootnote == "Sill’s maker first, then code that came from other people. Each name opens the person’s GitHub page.")
// Sill's maker first among the contributors in both apps (Noah, 2026-12-21: "please add me to the top of the list of
// contributors", then "can you just write 'creator and maintainer of Sill'"): his name, his GitHub page (the
// repository's owner), that line and no list of work; not one of `contributors`, which the site's page lists.
check("the maker: Noah Saffer, Saffsanity's page", Thanks.maker == Thanks.Person(name: "Noah Saffer", login: "Saffsanity")
      && Thanks.profile(Thanks.maker.login)?.absoluteString == "https://github.com/Saffsanity")
check("the maker's line: \"Creator and maintainer of Sill\"", Thanks.Copy.makerLine == "Creator and maintainer of Sill")
check("the maker not among the contributors the site lists", !Thanks.contributors.contains { $0.person.login.lowercased() == Thanks.maker.login.lowercased() })
// The apps link to no tip page (docs/LAYOUT.md: tip links never in the iOS app): no sponsor page among the words.
check("no tip page named in the words", ![Thanks.Copy.rowFootnote, Thanks.Copy.intro, Thanks.Copy.sponsorsFootnote(asOf: Thanks.asOf),
      Thanks.Copy.contributorsFootnote, Thanks.Copy.makerLine].contains { $0.contains("github.com/sponsors") || $0.contains("ko-fi") || $0.contains("buymeacoffee") })

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
