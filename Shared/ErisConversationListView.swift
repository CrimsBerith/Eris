import SwiftUI
import ErisCore

/// Kayıtlı sohbetlerin listesi ve araması (iOS ve Mac ortak).
///
/// Arama kutusu boşken sohbetler en son konuşulan önce listelenir; yazınca başlık ve mesajlarda
/// büyük/küçük harf ve Türkçe karakter farkı gözetmeden arar ve eşleşen parçayı gösterir.
struct ErisConversationListView: View {
    @ObservedObject var session: ErisChatSession
    /// Bir sohbet açıldığında çağrılır (sayfayı kapatmak ya da sohbet bölümüne dönmek için).
    var onOpen: () -> Void = {}

    @State private var query = ""
    @State private var hits: [ErisConversationSearchHit] = []

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        List {
            if isSearching {
                ForEach(hits) { hit in
                    row(hit.summary, detail: hit.snippet)
                }
            } else {
                ForEach(session.conversations) { summary in
                    row(summary, detail: summary.preview)
                }
            }
        }
        .overlay {
            if isSearching && hits.isEmpty {
                ContentUnavailableView.search(text: query)
            } else if !isSearching && session.conversations.isEmpty {
                ContentUnavailableView(
                    "Henüz sohbet yok",
                    systemImage: "bubble.left.and.bubble.right",
                    description: Text("Eris ile yazıştığın sohbetler burada listelenir.")
                )
            }
        }
        .searchable(text: $query, prompt: Text("Sohbetlerde ara"))
        .onChange(of: query) { _, newValue in
            hits = session.searchConversations(newValue)
        }
        .onChange(of: session.conversations) { _, _ in
            if isSearching {
                hits = session.searchConversations(query)
            }
        }
        .onAppear {
            session.refreshConversations()
        }
    }

    private func row(_ summary: ErisConversationSummary, detail: String) -> some View {
        Button {
            session.openConversation(id: summary.id)
            onOpen()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if summary.id == session.currentConversationID {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(ErisTheme.bronzeHighlight)
                            .font(.caption)
                            .accessibilityLabel(Text("Açık sohbet"))
                    }
                    Group {
                        if summary.title.isEmpty {
                            Text("Yeni Sohbet")
                        } else {
                            Text(verbatim: summary.title)
                        }
                    }
                    .font(.headline)
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(summary.updatedAt, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Sohbeti açar"))
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                delete(summary.id)
            } label: {
                Label("Sil", systemImage: "trash")
            }
        }
        .contextMenu {
            Button(role: .destructive) {
                delete(summary.id)
            } label: {
                Label("Sil", systemImage: "trash")
            }
        }
    }

    private func delete(_ id: UUID) {
        withAnimation {
            session.deleteConversation(id: id)
            hits.removeAll { $0.id == id }
        }
    }
}
