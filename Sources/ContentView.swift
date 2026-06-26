import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: OverlayStore

    var body: some View {
        ZStack {
            ARTracingView(store: store)
                .ignoresSafeArea()

            // Guidance shown before the image is anchored to the surface.
            if !store.isPlaced {
                VStack {
                    Spacer()
                    hint
                        .padding(.bottom, 180)
                }
                .allowsHitTesting(false)
            }

            VStack {
                Spacer()
                ControlsView()
            }
        }
        .statusBarHidden(true)
    }

    @ViewBuilder
    private var hint: some View {
        Group {
            if store.sourceImage == nil {
                label("아래에서 트레이싱할 이미지를 먼저 선택하세요", system: "photo.on.rectangle.angled")
            } else if !store.surfaceReady {
                label("폰을 종이 위로 천천히 움직여 평면을 인식시키세요", system: "viewfinder")
            } else {
                label("종이를 탭하면 이미지가 붙습니다", system: "hand.tap.fill")
            }
        }
        .transition(.opacity)
        .animation(.easeInOut, value: store.surfaceReady)
    }

    private func label(_ text: String, system: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: system)
            Text(text)
                .font(.subheadline.weight(.medium))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

#Preview {
    ContentView().environmentObject(OverlayStore())
}
