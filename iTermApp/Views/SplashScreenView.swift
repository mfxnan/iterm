import SwiftUI
import AppCore

struct SplashScreenView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 18) {
                // macOS-inspired terminal icon card
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 9, height: 9)
                        Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 9, height: 9)
                        Circle().fill(Color(red: 0.15, green: 0.79, blue: 0.25)).frame(width: 9, height: 9)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(white: 0.15))

                    HStack(spacing: 4) {
                        Text(">_")
                            .font(.system(size: 32, weight: .bold, design: .monospaced))
                            .foregroundColor(Color(red: 0.19, green: 0.82, blue: 0.35))
                        Rectangle()
                            .fill(Color(red: 0.19, green: 0.82, blue: 0.35))
                            .frame(width: 14, height: 28)
                    }
                    .frame(width: 108, height: 74)
                    .background(Color(white: 0.06))
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: Color(red: 0.19, green: 0.82, blue: 0.35).opacity(0.2), radius: 24)

                VStack(spacing: 6) {
                    Text(AppIdentity.displayName)
                        .font(.system(size: 30, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)

                    Text(AppIdentity.tagline)
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.6))
                }
            }
        }
    }
}
