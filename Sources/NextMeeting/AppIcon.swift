import SwiftUI
import AppKit

/// The app icon: a calendar page with a video glyph and a green "live" dot.
struct AppIconArt: View {
    var body: some View {
        ZStack {
            // Transparent margin, as the macOS icon grid asks for.
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.05, green: 0.52, blue: 1.0), Color(red: 0.42, green: 0.32, blue: 0.95)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 824, height: 824)
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .center))
                        .frame(width: 824, height: 824)
                )
                .shadow(color: .black.opacity(0.35), radius: 28, y: 18)

            // Calendar page
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 96, style: .continuous).fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 16, y: 10)
                // header band
                Rectangle()
                    .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.55, blue: 0.10), Color(red: 1.0, green: 0.68, blue: 0.10)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: 118)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 96, topTrailingRadius: 96))
                // binder rings
                HStack(spacing: 190) {
                    Capsule().fill(Color(white: 0.2)).frame(width: 34, height: 92)
                    Capsule().fill(Color(white: 0.2)).frame(width: 34, height: 92)
                }
                .offset(y: -34)
                // video glyph
                Image(systemName: "video.fill")
                    .font(.system(size: 220, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Color(red: 0.05, green: 0.52, blue: 1.0), Color(red: 0.42, green: 0.32, blue: 0.95)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
                    .offset(y: 190)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .frame(width: 500, height: 470)
            .offset(y: 16)

            // live dot
            Circle().fill(Color(red: 0.19, green: 0.82, blue: 0.35))
                .frame(width: 128, height: 128)
                .overlay(Circle().strokeBorder(.white, lineWidth: 18))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
                .offset(x: 250, y: 190)
        }
        .frame(width: 1024, height: 1024)
    }
}

enum AppIconRenderer {
    @MainActor
    static func render(to path: String) {
        let r = ImageRenderer(content: AppIconArt())
        r.scale = 1
        if let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }
}


/// A 1600x840 banner for sharing. Uses the real screenshots in docs/assets.
struct BannerArt: View {
    let assets: String
    private func img(_ n: String) -> Image {
        Image(nsImage: NSImage(contentsOfFile: "\(assets)/\(n)") ?? NSImage())
    }
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.06, green: 0.08, blue: 0.20), Color(red: 0.20, green: 0.16, blue: 0.55)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: 60) {
                VStack(alignment: .leading, spacing: 22) {
                    img("app-icon.png").resizable().frame(width: 120, height: 120)
                    Text("Next Meeting")
                        .font(.system(size: 76, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    Text("Your meetings in the Mac menu bar.\nOne click to join.")
                        .font(.system(size: 34, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.8))
                    HStack(spacing: 14) {
                        img("icon-join-live.png").resizable().scaledToFit().frame(height: 64)
                        Text("brew install --cask gitSambhal/tap/next-meeting")
                            .font(.system(size: 22, weight: .semibold, design: .monospaced)).foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(.top, 8)
                }
                img("pop-live-dark.png").resizable().scaledToFit().frame(height: 700)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
            }
            .padding(.horizontal, 90)
        }
        .frame(width: 1600, height: 840)
    }
}

extension AppIconRenderer {
    @MainActor
    static func renderBanner(assets: String, to path: String) {
        let r = ImageRenderer(content: BannerArt(assets: assets))
        r.scale = 1
        if let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }
}
