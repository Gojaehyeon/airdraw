import SwiftUI
import PhotosUI

/// Bottom control panel: pick image, adjust opacity, choose a look filter,
/// lock the overlay, and reset placement.
struct ControlsView: View {
    @EnvironmentObject private var store: OverlayStore
    @State private var pickerItem: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 14) {
            if store.isPlaced {
                opacityRow
            }
            if store.sourceImage != nil {
                filterRow
            }
            actionRow
        }
        .padding(16)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .animation(.easeInOut(duration: 0.2), value: store.isPlaced)
        .animation(.easeInOut(duration: 0.2), value: store.sourceImage != nil)
        .onChange(of: pickerItem) { _, newItem in
            Task { await load(newItem) }
        }
    }

    // MARK: Rows

    private var opacityRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "circle.dotted")
            Slider(value: $store.opacity, in: 0.05...1.0)
            Text("\(Int(store.opacity * 100))%")
                .font(.caption.monospacedDigit())
                .frame(width: 40, alignment: .trailing)
        }
        .foregroundStyle(.white)
    }

    private var filterRow: some View {
        Picker("필터", selection: $store.filter) {
            ForEach(TraceFilter.allCases) { filter in
                Label(filter.rawValue, systemImage: filter.systemImage).tag(filter)
            }
        }
        .pickerStyle(.segmented)
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                panelButton(store.sourceImage == nil ? "이미지 선택" : "이미지 변경",
                            system: "photo.badge.plus")
            }

            if store.isPlaced {
                Button {
                    store.locked.toggle()
                } label: {
                    panelButton(store.locked ? "잠금 해제" : "잠금",
                                system: store.locked ? "lock.fill" : "lock.open",
                                tint: store.locked ? .orange : .white)
                }

                Button {
                    store.reset()
                } label: {
                    panelButton("다시", system: "arrow.counterclockwise")
                }
            }
        }
    }

    private func panelButton(_ title: String, system: String, tint: Color = .white) -> some View {
        VStack(spacing: 4) {
            Image(systemName: system).font(.system(size: 18, weight: .semibold))
            Text(title).font(.caption2.weight(.medium))
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Image loading

    private func load(_ item: PhotosPickerItem?) async {
        guard let item,
              let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        store.sourceImage = image
    }
}
