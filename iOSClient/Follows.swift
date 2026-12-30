import SwiftUI

/// Draws what shows a `News`, again at each word of it, and nothing around it.
struct Follows<Value, Content: View>: View {
    @ObservedObject private var news: News<Value>
    private let content: (Value) -> Content

    init(_ news: News<Value>, @ViewBuilder content: @escaping (Value) -> Content) {
        self.news = news
        self.content = content
    }

    var body: some View { content(news.value) }
}
