import SwiftUI

public extension Notification.Name {
    static let openSongShareCard = Notification.Name("anotherMusicOpenSongShareCard")
}

/// Shared right-click menu: queue actions, like, share card, and "Do not suggest" for the song and each credited artist.
private struct SongContextMenuModifier: ViewModifier {
    let song: SongItem
    let artistOnly: Bool

    func body(content: Content) -> some View {
        content.contextMenu {
            let library = LibraryStore.shared
            if !artistOnly && song.kind == .song {
                Button("Play Next") { AudioPlayerService.shared.playNext(song) }
                Button("Add to Queue") { AudioPlayerService.shared.appendToQueue(song) }
                Button(library.isLiked(song) ? "Unlike" : "Like") { library.toggleLike(song) }
                Button("Share Song Card…") {
                    NotificationCenter.default.post(name: .openSongShareCard, object: song)
                }
                Button("Share to Streaming App…") {
                    NotificationCenter.default.post(name: .openStreamingShare, object: song)
                }
                Divider()
                Button("Do not suggest this song") {
                    library.blockSong(id: song.id, title: song.title, artist: song.artist)
                }
            }
            let source = song.kind == .artist ? song.title : song.artist
            ForEach(LibraryStore.extractArtistTokens(from: source), id: \.self) { name in
                Button("Do not suggest \(name)") { library.blockArtist(name) }
            }
        }
    }
}

public extension View {
    func songContextMenu(for song: SongItem, artistOnly: Bool = false) -> some View {
        modifier(SongContextMenuModifier(song: song, artistOnly: artistOnly))
    }
}
