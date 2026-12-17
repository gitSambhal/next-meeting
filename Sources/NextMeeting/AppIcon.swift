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
