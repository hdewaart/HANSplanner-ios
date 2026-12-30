import SwiftUI
import UIKit

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct SharedFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

struct FileLibraryShareSheet: UIViewControllerRepresentable {
    let urls: [URL]

    init(url: URL) {
        urls = [url]
    }

    init(urls: [URL]) {
        self.urls = urls
    }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: urls, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
