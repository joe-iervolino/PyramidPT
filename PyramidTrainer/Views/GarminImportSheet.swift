import SafariServices
import SwiftUI
import UIKit

/// After a workout is saved as a .FIT file: how to get it into Garmin Connect.
/// Garmin's phone app only imports routes from shared files, so finished workouts
/// go in through Garmin's Import Data web page, opened here inside the app.
/// Signing in happens on Garmin's own page; the app never sees the password.
struct GarminImportSheet: View {
    let fileURL: URL

    @Environment(\.dismiss) private var dismiss
    @State private var showingImportPage = false
    @State private var showingShareSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Saved as")
                            .font(.subheadline)
                            .foregroundStyle(Theme.mute)
                        Text(fileURL.lastPathComponent)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text("Files › On My iPhone › Pyramid PT › \(GarminExport.exportFolderName)")
                            .font(.subheadline)
                            .foregroundStyle(Theme.mute)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        step(1, "Tap Open Garmin Import. Sign in to Garmin if asked, and tick Remember Me so you only have to do it once.")
                        step(2, "Tap Browse, go to the folder above and pick this file.")
                        step(3, "Tap Import Data. It shows up in Garmin Connect as a Strength Training workout with your sets.")
                    }

                    Button {
                        showingImportPage = true
                    } label: {
                        Text("Open Garmin Import")
                            .font(Theme.heading(22))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Theme.red, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showingShareSheet = true
                    } label: {
                        Label("More options", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(CardButtonStyle())
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle("Add to Garmin Connect")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .fullScreenCover(isPresented: $showingImportPage) {
            SafariView(url: GarminExport.importPage)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showingShareSheet) {
            ShareSheet(items: [fileURL])
                .ignoresSafeArea()
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(Theme.number(20))
                .foregroundStyle(Theme.red)
                .frame(width: 18)
            Text(text)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A web page shown in Safari inside the app.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// The standard iOS share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
